#pragma once

#include <QHash>
#include <QMatrix4x4>
#include <QVector3D>

#include "features/cyberspace/city.h"

namespace waku::cyberspace {

// Where the camera is and where it looks. Yaw turns about the vertical axis (0 looks along -Z,
// positive turns right), pitch looks up (positive) and down; both in radians.
struct Pose {
  QVector3D position;
  float yaw = 0;
  float pitch = 0;
};

QVector3D forwardOf(const Pose& pose);
QVector3D rightOf(const Pose& pose);
// A pose at `from` looking at `target`.
Pose lookingAt(const QVector3D& from, const QVector3D& target);

QMatrix4x4 viewMatrix(const Pose& pose);
// Perspective with clip depth 0..1 (Direct3D), 60 degrees tall.
QMatrix4x4 projectionMatrix(float aspect);
// The direction of the ray through a point of the view; x and y from 0 (left, top) to 1.
QVector3D rayThrough(const Pose& pose, float aspect, float x, float y);

// The idle flight: a slow orbit around a city of that radius and height, `seconds` into it.
Pose driftPose(float seconds, float radius, float height);
// In front of one of a tower's faces, low, looking up along it: the face nearest `from` whose
// front is not inside another tower.
Pose towerPose(const City& city, int tower, const QVector3D& from);
// Close enough to a drawer to read its name.
Pose drawerPose(const Drawer& drawer);
// Above and outside a city, looking at its core: where a visit starts.
Pose arrivalPose(float radius, float height);

// What the keys ask for, each from -1 to 1.
struct Steering {
  float forward = 0;
  float right = 0;
  float up = 0;
  float turn = 0;  // right
  float tilt = 0;  // up
  bool boost = false;

  bool any() const { return forward != 0 || right != 0 || up != 0 || turn != 0 || tilt != 0; }
};

// The flight keys that are down. A key is known by its place on the keyboard (`scanCode`, the PC
// keyboard's code; 0 when it is not known), so that W A S D fly in any keyboard layout and a key
// let go with or without Shift is the key that was pressed; without a place, by `key` (Qt::Key).
// W/S or Up/Down move along the view, A/D sideways, Space and C or Ctrl up and down, Q/E or
// Left/Right turn, Page Up/Down tilt, Shift is faster.
class HeldKeys {
 public:
  void press(int key, quint32 scanCode);
  void release(int key, quint32 scanCode);
  void clear() { held_.clear(); }
  Steering steering() const;

 private:
  QHash<quint64, int> held_;  // the key's identity -> its control
};

// The camera's motion. It drifts (follows driftPose, easing into it from wherever it is) until
// it is flown: steered with the keys, turned with the mouse, or sent to a pose.
class Camera {
 public:
  void setBounds(float radius, float height);
  const Pose& pose() const { return pose_; }
  void jump(const Pose& pose);

  // One step of `dt` seconds. `flying`: the keys steer and a flight to a pose runs; else drift.
  void advance(float dt, const Steering& steering, bool flying);
  void turn(float yaw, float pitch);
  // Flies to `target` in about `seconds` (eased); steering cancels it.
  void flyTo(const Pose& target, float seconds);
  bool travelling() const { return travel_ < 1; }

 private:
  void clamp();

  Pose pose_;
  QVector3D velocity_;
  Pose from_;
  Pose to_;
  float travel_ = 1;  // 0..1 along from_ -> to_
  float travelSeconds_ = 1;
  float clock_ = 0;  // seconds of drift
  float radius_ = 100;
  float height_ = 30;
};

}  // namespace waku::cyberspace
