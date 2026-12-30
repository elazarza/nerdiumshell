#include "features/cyberspace/camera.h"

#include <algorithm>
#include <cmath>
#include <numbers>

namespace waku::cyberspace {
namespace {

constexpr float kPi = std::numbers::pi_v<float>;
constexpr float kFovDegrees = 60.0F;
constexpr float kNear = 0.5F;
constexpr float kFar = 6000.0F;
constexpr float kSpeed = 25.0F;
constexpr float kBoost = 90.0F;

float wrap(float angle) {
  while (angle > kPi) angle -= 2 * kPi;
  while (angle < -kPi) angle += 2 * kPi;
  return angle;
}

Pose mix(const Pose& a, const Pose& b, float t) {
  Pose out;
  out.position = a.position + (b.position - a.position) * t;
  out.yaw = a.yaw + wrap(b.yaw - a.yaw) * t;
  out.pitch = a.pitch + (b.pitch - a.pitch) * t;
  return out;
}

QVector3D orbit(float angle, float radius, float height) {
  return {radius * std::cos(angle), height, radius * std::sin(angle)};
}

}  // namespace

QVector3D forwardOf(const Pose& pose) {
  const float c = std::cos(pose.pitch);
  return {std::sin(pose.yaw) * c, std::sin(pose.pitch), -std::cos(pose.yaw) * c};
}

QVector3D rightOf(const Pose& pose) { return {std::cos(pose.yaw), 0, std::sin(pose.yaw)}; }

Pose lookingAt(const QVector3D& from, const QVector3D& target) {
  Pose pose;
  pose.position = from;
  const QVector3D d = (target - from).normalized();
  if (d.isNull()) return pose;
  pose.pitch = std::asin(std::clamp(d.y(), -1.0F, 1.0F));
  pose.yaw = std::atan2(d.x(), -d.z());
  return pose;
}

QMatrix4x4 viewMatrix(const Pose& pose) {
  QMatrix4x4 view;
  view.lookAt(pose.position, pose.position + forwardOf(pose), QVector3D(0, 1, 0));
  return view;
}

QMatrix4x4 projectionMatrix(float aspect) {
  QMatrix4x4 perspective;
  perspective.perspective(kFovDegrees, aspect, kNear, kFar);
  // Qt's clip depth is -1..1 (OpenGL); Direct3D's is 0..1.
  QMatrix4x4 depth;
  depth(2, 2) = 0.5F;
  depth(2, 3) = 0.5F;
  return depth * perspective;
}

QVector3D rayThrough(const Pose& pose, float aspect, float x, float y) {
  const float tanHalf = std::tan(kFovDegrees * kPi / 360.0F);
  const QVector3D forward = forwardOf(pose);
  const QVector3D right = rightOf(pose);
  const QVector3D up = QVector3D::crossProduct(right, forward);
  return (forward + right * ((2 * x - 1) * tanHalf * aspect) + up * ((1 - 2 * y) * tanHalf))
      .normalized();
}

Pose driftPose(float seconds, float radius, float height) {
  const float angle = seconds * 0.035F;
  const float r = radius * (0.85F + 0.3F * std::sin(seconds * 0.05F)) + 30.0F;
  const float h = std::max(8.0F, height * (0.55F + 0.35F * std::sin(seconds * 0.031F)));
  const QVector3D position = orbit(angle, r, h);
  // Partly at the core, partly along the way, so the towers pass by instead of only turning.
  const QVector3D ahead = orbit(angle + 0.6F, r, h);
  const QVector3D target = QVector3D(0, height * 0.35F, 0) * 0.6F + ahead * 0.4F;
  return lookingAt(position, target);
}

Pose towerPose(const City& city, int tower, const QVector3D& from) {
  const Box& box = city.towers[static_cast<size_t>(tower)].box;
  const float eyeHeight = std::clamp(box.half.y(), 4.0F, 9.0F);
  static const QVector3D sides[4] = {{0, 0, 1}, {1, 0, 0}, {0, 0, -1}, {-1, 0, 0}};
  QVector3D best;
  float bestScore = 1e30F;
  for (const QVector3D& side : sides) {
    QVector3D position = box.centre + side * (box.half.x() + 9.0F);
    position.setY(eyeHeight);
    float score = (position - from).length();
    for (size_t i = 0; i < city.towers.size(); ++i) {
      const Box& other = city.towers[i].box;
      if (static_cast<int>(i) != tower &&
          std::abs(position.x() - other.centre.x()) < other.half.x() + 3.0F &&
          std::abs(position.z() - other.centre.z()) < other.half.z() + 3.0F) {
        score += 1e6F;  // inside, or against, another tower
      }
    }
    if (score < bestScore) {
      bestScore = score;
      best = position;
    }
  }
  const float lookHeight = std::min(box.half.y() * 2 - 2.0F, eyeHeight + 5.0F);
  return lookingAt(best, QVector3D(box.centre.x(), lookHeight, box.centre.z()));
}

Pose drawerPose(const Drawer& drawer) {
  return lookingAt(drawer.box.centre + drawer.normal * 7.0F, drawer.box.centre);
}

Pose arrivalPose(float radius, float height) {
  const float r = radius * 0.9F + 40.0F;
  return lookingAt(QVector3D(r * 0.7F, height * 0.9F + 15.0F, r * 0.7F),
                   QVector3D(0, height * 0.4F, 0));
}

namespace {

enum Control {
  kNone,
  kForward,
  kBack,
  kLeft,
  kRight,
  kUp,
  kDown,
  kTurnLeft,
  kTurnRight,
  kTiltUp,
  kTiltDown,
  kFaster
};

// The letter keys by their place (the PC keyboard's scan codes, the same in every layout).
Control controlAt(quint32 scanCode) {
  switch (scanCode) {
    case 0x11:  // W
      return kForward;
    case 0x1F:  // S
      return kBack;
    case 0x1E:  // A
      return kLeft;
    case 0x20:  // D
      return kRight;
    case 0x10:  // Q
      return kTurnLeft;
    case 0x12:  // E
      return kTurnRight;
    case 0x2E:  // C
      return kDown;
    default:
      return kNone;
  }
}

Control controlOf(int key) {
  switch (key) {
    case Qt::Key_W:
    case Qt::Key_Up:
      return kForward;
    case Qt::Key_S:
    case Qt::Key_Down:
      return kBack;
    case Qt::Key_A:
      return kLeft;
    case Qt::Key_D:
      return kRight;
    case Qt::Key_Space:
      return kUp;
    case Qt::Key_C:
    case Qt::Key_Control:
      return kDown;
    case Qt::Key_Q:
    case Qt::Key_Left:
      return kTurnLeft;
    case Qt::Key_E:
    case Qt::Key_Right:
      return kTurnRight;
    case Qt::Key_PageUp:
      return kTiltUp;
    case Qt::Key_PageDown:
      return kTiltDown;
    case Qt::Key_Shift:
      return kFaster;
    default:
      return kNone;
  }
}

// A key with a place is that place, whatever it types; one without is its Qt key.
quint64 identityOf(int key, quint32 scanCode) {
  return scanCode != 0 ? scanCode : (quint64{1} << 32) | static_cast<quint32>(key);
}

}  // namespace

void HeldKeys::press(int key, quint32 scanCode) {
  Control control = controlAt(scanCode);
  // A letter of another place (a layout that moves the letters) does not steer as well.
  if (control == kNone && (scanCode == 0 || key < Qt::Key_A || key > Qt::Key_Z)) {
    control = controlOf(key);
  }
  if (control != kNone) held_.insert(identityOf(key, scanCode), control);
}

void HeldKeys::release(int key, quint32 scanCode) { held_.remove(identityOf(key, scanCode)); }

Steering HeldKeys::steering() const {
  bool down[kFaster + 1] = {};
  for (const int control : held_) down[control] = true;
  const auto axis = [&down](Control plus, Control minus) {
    return (down[plus] ? 1.0F : 0.0F) - (down[minus] ? 1.0F : 0.0F);
  };
  Steering s;
  s.forward = axis(kForward, kBack);
  s.right = axis(kRight, kLeft);
  s.up = axis(kUp, kDown);
  s.turn = axis(kTurnRight, kTurnLeft);
  s.tilt = axis(kTiltUp, kTiltDown);
  s.boost = down[kFaster];
  return s;
}

void Camera::setBounds(float radius, float height) {
  radius_ = radius;
  height_ = height;
}

void Camera::jump(const Pose& pose) {
  pose_ = pose;
  velocity_ = {};
  travel_ = 1;
  clamp();
}

void Camera::turn(float yaw, float pitch) {
  travel_ = 1;
  pose_.yaw = wrap(pose_.yaw + yaw);
  pose_.pitch += pitch;
  clamp();
}

void Camera::flyTo(const Pose& target, float seconds) {
  from_ = pose_;
  to_ = target;
  travel_ = 0;
  travelSeconds_ = std::max(0.05F, seconds);
  velocity_ = {};
}

void Camera::advance(float dt, const Steering& steering, bool flying) {
  dt = std::clamp(dt, 0.0F, 0.25F);
  if (!flying) {
    clock_ += dt;
    travel_ = 1;
    velocity_ = {};
    pose_ = mix(pose_, driftPose(clock_, radius_, height_), 1 - std::exp(-dt * 0.6F));
    clamp();
    return;
  }
  if (steering.any()) travel_ = 1;
  if (travel_ < 1) {
    travel_ = std::min(1.0F, travel_ + dt / travelSeconds_);
    const float eased = travel_ * travel_ * (3 - 2 * travel_);
    pose_ = mix(from_, to_, eased);
    return;
  }
  const QVector3D wanted = (forwardOf(pose_) * steering.forward + rightOf(pose_) * steering.right +
                            QVector3D(0, 1, 0) * steering.up) *
                           (steering.boost ? kBoost : kSpeed);
  velocity_ += (wanted - velocity_) * (1 - std::exp(-dt * 6.0F));
  pose_.position += velocity_ * dt;
  pose_.yaw = wrap(pose_.yaw + steering.turn * 1.4F * dt);
  pose_.pitch += steering.tilt * 1.0F * dt;
  clamp();
}

void Camera::clamp() {
  pose_.pitch = std::clamp(pose_.pitch, -1.45F, 1.45F);
  const float reach = radius_ * 2.5F + 200.0F;
  pose_.position.setX(std::clamp(pose_.position.x(), -reach, reach));
  pose_.position.setZ(std::clamp(pose_.position.z(), -reach, reach));
  pose_.position.setY(std::clamp(pose_.position.y(), 1.5F, height_ * 2 + 200.0F));
}

}  // namespace waku::cyberspace
