#include "features/cyberspace/qml/cyber_scene.h"

#include <QtQuick/qsgtexture_platform.h>

#include <QCoreApplication>
#include <QCursor>
#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QHoverEvent>
#include <QKeyEvent>
#include <QLocale>
#include <QMouseEvent>
#include <QPointer>
#include <QQuickWindow>
#include <QRunnable>
#include <QSGRendererInterface>
#include <QSGSimpleTextureNode>
#include <QSGTexture>
#include <QThreadPool>
#include <QUrl>
#include <QWheelEvent>
#include <algorithm>
#include <cmath>
#include <cstring>

namespace waku::cyberspace {
namespace {

constexpr int kMaxHeight = 1440;  // the picture is drawn no taller and stretched

// Deletes the renderer and its texture wrapper on the render thread, where they were made.
class Cleanup final : public QRunnable {
 public:
  Cleanup(std::unique_ptr<SceneRenderer> renderer, QSGTexture* texture)
      : renderer_(std::move(renderer)), texture_(texture) {}
  void run() override {
    delete texture_;
    renderer_.reset();
  }

 private:
  std::unique_ptr<SceneRenderer> renderer_;
  QSGTexture* texture_;
};

QVector3D toVector(const QColor& colour) {
  return {colour.redF(), colour.greenF(), colour.blueF()};
}

}  // namespace

CyberScene::CyberScene(QQuickItem* parent) : QQuickItem(parent) {
  setFlag(ItemHasContents, true);
  setAcceptHoverEvents(true);
  connect(&tick_, &QTimer::timeout, this, &CyberScene::tick);
  tick_.setTimerType(Qt::PreciseTimer);
  rescan_.setSingleShot(true);
  rescan_.setInterval(2000);
  connect(&rescan_, &QTimer::timeout, this, [this] {
    if (!city_.path.isEmpty()) load(city_.path, true);
  });
  connect(&watcher_, &QFileSystemWatcher::directoryChanged, this, [this] {
    if (playing_) {
      rescan_.start();
    } else {
      stale_ = true;
    }
  });
  clock_.start();
}

CyberScene::~CyberScene() {
  if (cancel_) cancel_->store(true);
  delete texture_;
  texture_ = nullptr;
  renderer_.reset();
}

QString CyberScene::homePath() const { return home_.isEmpty() ? QDir::homePath() : home_; }

void CyberScene::setHome(const QString& home) {
  QString path = home;
  if (path.startsWith(QLatin1String("file:"))) path = QUrl(path).toLocalFile();
  if (path == home_) return;
  home_ = path;
  emit homeChanged();
  if (started_) navigate(homePath());
}

void CyberScene::setPlaying(bool playing) {
  if (playing == playing_) return;
  playing_ = playing;
  emit playingChanged();
  if (playing_ && stale_) {
    stale_ = false;
    rescan_.start();
  }
  updateTimer();
  update();
}

void CyberScene::setFlying(bool flying) {
  if (flying == flying_) return;
  flying_ = flying;
  setAcceptedMouseButtons(flying_ ? Qt::AllButtons : Qt::NoButton);
  keys_.clear();
  anchored_ = false;
  inside_ = -1;
  updateCursor();
  if (!flying_) {
    look_ = {};
    geometryDirty_ = true;
    updateInfo();
  }
  emit flyingChanged();
}

void CyberScene::setMouseLook(bool on) {
  if (on == mouseLook_) return;
  mouseLook_ = on;
  anchored_ = false;
  updateCursor();
  emit mouseLookChanged();
}

// Steered by the mouse, the cursor is held in the middle of the view and not shown: the crosshair
// there is what points.
void CyberScene::updateCursor() {
  if (steeredByMouse()) {
    setCursor(Qt::BlankCursor);
  } else {
    unsetCursor();
  }
}

QPointF CyberScene::aim(const QPointF& cursor) const {
  return steeredByMouse() ? QPointF(width() / 2, height() / 2) : cursor;
}

void CyberScene::steerWithMouse() {
  QQuickWindow* win = window();
  if (!win || !win->isActive()) {
    anchored_ = false;
    return;
  }
  const QPoint now = QCursor::pos();
  if (anchored_) {
    const QPoint delta = now - anchor_;
    if (delta.isNull()) return;
    // Not while it flies to what was clicked: the smallest move would stop that.
    if (!camera_.travelling()) {
      camera_.turn(static_cast<float>(delta.x()) * 0.0028F,
                   static_cast<float>(-delta.y()) * 0.0028F);
    }
  }
  QCursor::setPos(win->mapToGlobal(QPoint(win->width() / 2, win->height() / 2)));
  // Where it really went (scaling rounds it), so that holding it there turns nothing.
  anchor_ = QCursor::pos();
  anchored_ = true;
}

void CyberScene::setMaxFps(int fps) {
  fps = std::clamp(fps, 5, 144);
  if (fps == maxFps_) return;
  maxFps_ = fps;
  emit maxFpsChanged();
  tick_.stop();
  updateTimer();
}

void CyberScene::setAccent(const QColor& colour) {
  if (colour == accent_) return;
  accent_ = colour;
  geometryDirty_ = true;
  emit paletteChanged();
}

void CyberScene::setAccent2(const QColor& colour) {
  if (colour == accent2_) return;
  accent2_ = colour;
  geometryDirty_ = true;
  emit paletteChanged();
}

void CyberScene::setBackground(const QColor& colour) {
  if (colour == background_) return;
  background_ = colour;
  emit paletteChanged();
}

void CyberScene::setFailed(bool failed) {
  if (failed == failed_) return;
  failed_ = failed;
  emit failedChanged();
  updateTimer();
}

void CyberScene::setBusy(bool busy) {
  if (busy == busy_) return;
  busy_ = busy;
  emit busyChanged();
}

// Not playing, the city is still drawn a few times after it changes, so what shows is the city
// and not an empty window.
bool CyberScene::needStill() const {
  return !started_ || busy_ || pending_.has_value() || fade_ > 0.001F || !atlas_.idle() ||
         geometryDirty_ || stillFrames_ < 3;
}

void CyberScene::updateTimer() {
  const bool run = (playing_ || needStill()) && !failed_ && isVisible() && window();
  if (run) {
    if (!started_) {
      started_ = true;
      load(homePath(), false);
    }
    if (!tick_.isActive()) {
      lastTickNs_ = clock_.nsecsElapsed();
      tick_.start(1000 / maxFps_);
    }
  } else {
    tick_.stop();
  }
}

void CyberScene::itemChange(ItemChange change, const ItemChangeData& value) {
  if (change == ItemSceneChange || change == ItemVisibleHasChanged) updateTimer();
  QQuickItem::itemChange(change, value);
}

void CyberScene::releaseResources() {
  if (window() && (renderer_ || texture_)) {
    window()->scheduleRenderJob(new Cleanup(std::move(renderer_), texture_), QQuickWindow::NoStage);
    texture_ = nullptr;
    wrapped_ = nullptr;
    device_ = nullptr;
  }
}

// ---------------------------------------------------------------- folders

void CyberScene::navigate(const QString& path) {
  if (path.isEmpty()) return;
  fadeTarget_ = 1;
  load(path, false);
}

void CyberScene::load(const QString& path, bool refresh) {
  if (cancel_) cancel_->store(true);
  cancel_ = std::make_shared<std::atomic_bool>(false);
  const quint64 id = ++scanId_;
  // Another folder is shown once the picture has faded out, so it stays faded out until the
  // listing is here, however long the scan takes.
  if (!refresh) fadeTarget_ = 1;
  setBusy(true);
  updateTimer();
  QThreadPool::globalInstance()->start(
      [self = QPointer<CyberScene>(this), path, cancel = cancel_, id, refresh] {
        Listing listing = scanFolder(path, Limits{}, cancel.get());
        QMetaObject::invokeMethod(
            QCoreApplication::instance(),
            [self, listing = std::move(listing), id, refresh]() mutable {
              if (self) self->arrived(std::move(listing), id, refresh);
            },
            Qt::QueuedConnection);
      });
}

void CyberScene::arrived(Listing listing, quint64 id, bool refresh) {
  if (id != scanId_) return;
  setBusy(false);
  if (!listing.ok) {
    // A folder that cannot be read: stay where we are.
    fadeTarget_ = 0;
    return;
  }
  if (refresh) {
    apply(listing, true);
  } else {
    pending_ = std::move(listing);
  }
}

void CyberScene::apply(const Listing& listing, bool refresh) {
  const QString before = city_.path;
  city_ = buildCity(listing, QDateTime::currentMSecsSinceEpoch());
  atlas_.reset(city_);
  look_ = {};
  camera_.setBounds(city_.radius, city_.height);
  if (!refresh) camera_.jump(arrivalPose(city_.radius, city_.height));
  inside_ = -1;
  geometryDirty_ = true;
  fadeTarget_ = 0;
  stillFrames_ = 0;
  if (!watcher_.directories().isEmpty()) watcher_.removePaths(watcher_.directories());
  watcher_.addPath(city_.path);
  updateInfo();
  if (before != city_.path) emit pathChanged();
}

void CyberScene::goUp() { navigate(parentFolder(city_.path)); }

void CyberScene::goHome() { navigate(homePath()); }

void CyberScene::enter(int tower) {
  if (tower <= 0 || tower >= static_cast<int>(city_.towers.size())) return;
  navigate(city_.towers[static_cast<size_t>(tower)].path);
}

void CyberScene::open(int drawer) {
  if (drawer < 0 || drawer >= static_cast<int>(city_.drawers.size())) return;
  const QString path = city_.drawers[static_cast<size_t>(drawer)].path;
  if (city_.drawers[static_cast<size_t>(drawer)].folder) {
    navigate(path);
    return;
  }
  if (QDesktopServices::openUrl(QUrl::fromLocalFile(path))) emit opened(path);
}

void CyberScene::activate() {
  // A chosen folder drawer is the folder to go into.
  if (look_.selectedDrawer >= 0 &&
      city_.drawers[static_cast<size_t>(look_.selectedDrawer)].folder) {
    open(look_.selectedDrawer);
    return;
  }
  const QPointF centre(width() / 2, height() / 2);
  const QPointF point = aim(hovering_ ? hover_ : centre);
  const EnterAction action = enterAction(look_.targetTower, look_.selectedDrawer, hitAt(point));
  switch (action.kind) {
    case EnterAction::GoInto:
      enter(action.index);
      break;
    case EnterAction::Open:
      open(action.index);
      break;
    case EnterAction::Choose:
      click(point);
      break;
    case EnterAction::Nothing: {
      // Nothing chosen or pointed at: the folder of the tower the camera is at.
      const int near = towerNear(city_, camera_.pose().position, 16.0F);
      if (near > 0) enter(near);
      break;
    }
  }
}

void CyberScene::openChosen() {
  if (look_.selectedDrawer >= 0) open(look_.selectedDrawer);
}

// ---------------------------------------------------------------- each frame

void CyberScene::wantLabels() {
  // The drawers of the tower the camera is nearest to get their names.
  const QVector3D eye = camera_.pose().position;
  int nearest = -1;
  float best = 150.0F * 150.0F;
  for (size_t i = 0; i < city_.towers.size(); ++i) {
    const Tower& tower = city_.towers[i];
    if (tower.drawerCount == 0) continue;
    const float dx = tower.box.centre.x() - eye.x();
    const float dz = tower.box.centre.z() - eye.z();
    const float distance = dx * dx + dz * dz;
    if (distance < best) {
      best = distance;
      nearest = static_cast<int>(i);
    }
  }
  if (nearest >= 0) atlas_.want(city_, nearest);
}

void CyberScene::tick() {
  const qint64 now = clock_.nsecsElapsed();
  const float dt = std::clamp(static_cast<float>(now - lastTickNs_) / 1e9F, 0.0F, 0.25F);
  lastTickNs_ = now;
  time_ += dt;

  const float step = dt * 3.0F;
  fade_ = fade_ < fadeTarget_ ? std::min(fadeTarget_, fade_ + step)
                              : std::max(fadeTarget_, fade_ - step);
  if (pending_ && fade_ >= 0.99F) {
    const Listing listing = std::move(*pending_);
    pending_.reset();
    apply(listing, false);
  }

  camera_.advance(dt, flying_ ? keys_.steering() : Steering{}, flying_);
  if (flying_ && !camera_.travelling() && !pending_ && !busy_) {
    // Flown into a tower: into its folder. Once for each time it is flown into, so a folder that
    // cannot be read is not asked for again and again.
    const int inside = towerAround(city_, camera_.pose().position);
    if (inside != inside_) {
      inside_ = inside;
      if (inside > 0) enter(inside);
    }
  }
  // The crosshair points at something else as the view moves, not only as the mouse does.
  if (steeredByMouse()) pointAt(QPointF(width() / 2, height() / 2));
  if (atlas_.idle()) wantLabels();
  if (atlas_.work(24, &atlasUpdates_)) geometryDirty_ = true;
  if (atlasUpdates_.size() > 600) {
    // Nothing has drawn for a while: one upload of everything is cheaper than these.
    atlasUpdates_.clear();
    atlasWhole_ = true;
  }
  if (geometryDirty_ || !geometry_) {
    geometryDirty_ = false;
    const Palette palette{toVector(accent_), toVector(accent2_), toVector(background_)};
    auto geometry = std::make_shared<Geometry>(buildGeometry(city_, palette, look_, atlas_));
    geometry->revision = ++revision_;
    geometry_ = std::move(geometry);
  }
  update();
  if (!playing_) {
    ++stillFrames_;
    if (!needStill()) tick_.stop();
  }
}

float CyberScene::aspect() const {
  return height() > 0 ? static_cast<float>(width() / height()) : 1.0F;
}

QSGNode* CyberScene::updatePaintNode(QSGNode* old, UpdatePaintNodeData*) {
  QQuickWindow* win = window();
  if (!win || renderFailed_ || width() <= 0 || height() <= 0 ||
      win->rendererInterface()->graphicsApi() != QSGRendererInterface::Direct3D11) {
    delete old;
    return nullptr;
  }
  void* device = win->rendererInterface()->getResource(win, QSGRendererInterface::DeviceResource);
  if (!renderer_ || device != device_) {
    delete texture_;
    texture_ = nullptr;
    wrapped_ = nullptr;
    device_ = device;
    renderer_ = makeWin32SceneRenderer();
    atlasWhole_ = true;
    if (!device || !renderer_->init(device)) {
      renderer_.reset();
      renderFailed_ = true;
      QMetaObject::invokeMethod(this, [this] { setFailed(true); }, Qt::QueuedConnection);
      delete old;
      return nullptr;
    }
  }

  Frame frame;
  const qreal ratio = win->effectiveDevicePixelRatio();
  QSizeF pixels(width() * ratio, height() * ratio);
  if (pixels.height() > kMaxHeight) pixels *= kMaxHeight / pixels.height();
  frame.size = QSize(std::max(16, qRound(pixels.width())), std::max(16, qRound(pixels.height())));
  const Pose pose = camera_.pose();
  const QMatrix4x4 viewProjection = projectionMatrix(aspect()) * viewMatrix(pose);
  std::memcpy(frame.viewProjection, viewProjection.constData(), sizeof frame.viewProjection);
  std::memcpy(frame.inverseViewProjection, viewProjection.inverted().constData(),
              sizeof frame.inverseViewProjection);
  frame.eye[0] = pose.position.x();
  frame.eye[1] = pose.position.y();
  frame.eye[2] = pose.position.z();
  frame.time = time_;
  frame.fade = fade_;
  frame.cityRadius = city_.radius;
  frame.palette = {toVector(accent_), toVector(accent2_), toVector(background_)};
  frame.geometry = geometry_;
  if (atlasWhole_) {
    atlasWhole_ = false;
    frame.atlas.push_back({0, 0, atlas_.image()});
  } else {
    frame.atlas = std::move(atlasUpdates_);
  }
  atlasUpdates_.clear();

  void* native = renderer_->render(frame);
  if (!native) {
    delete old;
    return nullptr;
  }
  if (native != wrapped_ || !texture_ || wrappedSize_ != renderer_->size()) {
    delete texture_;
    texture_ = QNativeInterface::QSGD3D11Texture::fromNative(native, win, renderer_->size());
    wrapped_ = native;
    wrappedSize_ = renderer_->size();
  }
  auto* node = static_cast<QSGSimpleTextureNode*>(old);
  if (!node) node = new QSGSimpleTextureNode;
  node->setTexture(texture_);
  node->setFiltering(QSGTexture::Linear);
  node->setRect(boundingRect());
  node->markDirty(QSGNode::DirtyMaterial);
  return node;
}

// ---------------------------------------------------------------- input

void CyberScene::keyPressEvent(QKeyEvent* event) {
  if (!flying_) {
    event->ignore();
    return;
  }
  // O by its place on the keyboard too, as the flight keys are (camera.h: HeldKeys).
  if (event->nativeScanCode() == 0x18 && event->key() != Qt::Key_O) {
    if (!event->isAutoRepeat()) openChosen();
    event->accept();
    return;
  }
  // Enter by its place as well (the main one, 0x1C; the number pad's has the same code).
  if ((event->nativeScanCode() & 0xFF) == 0x1C && event->key() != Qt::Key_Return &&
      event->key() != Qt::Key_Enter) {
    if (!event->isAutoRepeat()) activate();
    event->accept();
    return;
  }
  switch (event->key()) {
    case Qt::Key_Escape:
      emit leaveRequested();
      break;
    case Qt::Key_Return:
    case Qt::Key_Enter:
      if (!event->isAutoRepeat()) activate();
      break;
    case Qt::Key_Backspace:
      if (!event->isAutoRepeat()) goUp();
      break;
    case Qt::Key_O:
      if (!event->isAutoRepeat()) openChosen();
      break;
    case Qt::Key_Home:
      if (!event->isAutoRepeat()) goHome();
      break;
    default:
      if (!event->isAutoRepeat()) keys_.press(event->key(), event->nativeScanCode());
      break;
  }
  event->accept();
}

void CyberScene::keyReleaseEvent(QKeyEvent* event) {
  if (!event->isAutoRepeat()) keys_.release(event->key(), event->nativeScanCode());
  event->accept();
}

void CyberScene::focusOutEvent(QFocusEvent* event) {
  keys_.clear();
  anchored_ = false;
  QQuickItem::focusOutEvent(event);
}

Hit CyberScene::hitAt(const QPointF& point) const {
  if (width() <= 0 || height() <= 0) return {};
  const Pose pose = camera_.pose();
  const QVector3D ray = rayThrough(pose, aspect(), static_cast<float>(point.x() / width()),
                                   static_cast<float>(point.y() / height()));
  return pick(city_, pose.position, ray);
}

void CyberScene::updateInfo() {
  const auto towerText = [this](int index) {
    const Tower& tower = city_.towers[static_cast<size_t>(index)];
    return tower.name;
  };
  QString hover;
  if (look_.hoverDrawer >= 0) {
    hover = city_.drawers[static_cast<size_t>(look_.hoverDrawer)].name;
  } else if (look_.hoverTower >= 0) {
    hover = towerText(look_.hoverTower);
  }
  QString name;
  QString detail;
  if (look_.selectedDrawer >= 0) {
    const Drawer& drawer = city_.drawers[static_cast<size_t>(look_.selectedDrawer)];
    name = drawer.name;
    detail = drawer.folder
                 ? QStringLiteral("folder")
                 : sizeText(drawer.size) + QStringLiteral("  ·  ") +
                       QLocale().toString(QDateTime::fromMSecsSinceEpoch(drawer.modifiedMs),
                                          QLocale::ShortFormat);
  } else if (look_.targetTower >= 0) {
    const Tower& tower = city_.towers[static_cast<size_t>(look_.targetTower)];
    name = tower.name;
    detail = tower.core ? QStringLiteral("%1 files here").arg(tower.drawerCount + tower.more)
                        : QStringLiteral("%1 items").arg(tower.itemCount);
    if (tower.more > 0) detail += QStringLiteral("  ·  %1 not shown").arg(tower.more);
  }
  if (hover == hoverName_ && name == selectionName_ && detail == selectionDetail_) return;
  hoverName_ = hover;
  selectionName_ = name;
  selectionDetail_ = detail;
  emit infoChanged();
}

void CyberScene::click(const QPointF& point) {
  const Hit hit = hitAt(point);
  if (hit.drawer >= 0) {
    if (look_.selectedDrawer == hit.drawer) {
      open(hit.drawer);
      return;
    }
    look_.selectedDrawer = hit.drawer;
    look_.targetTower = hit.tower;
    atlas_.want(city_, hit.tower);
    camera_.flyTo(drawerPose(city_.drawers[static_cast<size_t>(hit.drawer)]), 1.0F);
  } else if (hit.tower >= 0) {
    if (look_.targetTower == hit.tower && look_.selectedDrawer < 0) {
      enter(hit.tower);
      return;
    }
    look_.selectedDrawer = -1;
    look_.targetTower = hit.tower;
    atlas_.want(city_, hit.tower);
    camera_.flyTo(towerPose(city_, hit.tower, camera_.pose().position), 1.4F);
  } else {
    look_.selectedDrawer = -1;
    look_.targetTower = -1;
  }
  geometryDirty_ = true;
  updateInfo();
}

void CyberScene::mousePressEvent(QMouseEvent* event) {
  forceActiveFocus();
  pressed_ = last_ = event->position();
  dragging_ = false;
  event->accept();
}

void CyberScene::mouseMoveEvent(QMouseEvent* event) {
  if (steeredByMouse()) {
    steerWithMouse();
    event->accept();
    return;
  }
  const QPointF point = event->position();
  if (!dragging_ && (point - pressed_).manhattanLength() > 5) dragging_ = true;
  if (dragging_) {
    const QPointF delta = point - last_;
    camera_.turn(static_cast<float>(delta.x()) * 0.004F, static_cast<float>(-delta.y()) * 0.004F);
  }
  last_ = point;
  event->accept();
}

void CyberScene::mouseReleaseEvent(QMouseEvent* event) {
  if (!dragging_ && !skipClick_ && event->button() == Qt::LeftButton) click(aim(event->position()));
  dragging_ = false;
  skipClick_ = false;
  event->accept();
}

void CyberScene::mouseDoubleClickEvent(QMouseEvent* event) {
  // The first click chose it; the second, coming as a double click, opens or enters it.
  skipClick_ = true;
  dragging_ = false;
  pressed_ = last_ = event->position();
  const Hit hit = hitAt(aim(event->position()));
  if (event->button() == Qt::LeftButton) {
    if (hit.drawer >= 0) {
      open(hit.drawer);
    } else if (hit.tower >= 0) {
      enter(hit.tower);
    }
  }
  event->accept();
}

void CyberScene::pointAt(const QPointF& point) {
  const Hit hit = hitAt(point);
  const int tower = hit.drawer >= 0 ? -1 : hit.tower;
  if (hit.drawer == look_.hoverDrawer && tower == look_.hoverTower) return;
  look_.hoverDrawer = hit.drawer;
  look_.hoverTower = tower;
  geometryDirty_ = true;
  updateInfo();
}

void CyberScene::hoverMoveEvent(QHoverEvent* event) {
  if (!flying_) return;
  if (steeredByMouse()) {
    steerWithMouse();
    return;
  }
  hover_ = event->position();
  hovering_ = true;
  pointAt(event->position());
}

void CyberScene::hoverLeaveEvent(QHoverEvent*) {
  hovering_ = false;
  if (steeredByMouse()) return;
  if (look_.hoverDrawer < 0 && look_.hoverTower < 0) return;
  look_.hoverDrawer = look_.hoverTower = -1;
  geometryDirty_ = true;
  updateInfo();
}

void CyberScene::wheelEvent(QWheelEvent* event) {
  if (!flying_) {
    event->ignore();
    return;
  }
  Pose target = camera_.pose();
  target.position +=
      forwardOf(target) * (static_cast<float>(event->angleDelta().y()) / 120.0F * 8.0F);
  camera_.flyTo(target, 0.25F);
  event->accept();
}

}  // namespace waku::cyberspace
