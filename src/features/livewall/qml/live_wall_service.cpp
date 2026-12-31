#include "features/livewall/qml/live_wall_service.h"

#include <QDebug>
#include <QPointer>
#include <QQmlEngine>
#include <QWindow>

#include "features/livewall/live_wall_rules.h"
#include "kernel/qt/live_desktop.h"

namespace waku::livewall {
namespace {

LiveWall::Deps realDeps() {
  LiveWall::Deps deps;
  deps.available = kernel::liveDesktop(QStringLiteral("livewall"));
  if (deps.available) {
    deps.layer = makeWin32DesktopLayer();
    deps.events = [](SystemEventCallbacks callbacks) {
      return makeWin32SystemEvents(std::move(callbacks));
    };
  }
  return deps;
}

}  // namespace

LiveWall::LiveWall(QObject* parent) : LiveWall(realDeps(), parent) {}

LiveWall::LiveWall(Deps deps, QObject* parent)
    : QObject(parent), layer_(std::move(deps.layer)), available_(deps.available && layer_) {
  if (deps.events) {
    SystemEventCallbacks callbacks;
    callbacks.locked = [this](bool) { bump(); };
    callbacks.displayOff = [this](bool) { bump(); };
    callbacks.onBattery = [this](bool) { bump(); };
    // The WorkerW the windows were in is gone with the old Explorer.
    callbacks.explorerRestarted = [this] {
      QTimer::singleShot(1500, this, [this] { reattachAll(); });
    };
    events_ = deps.events(std::move(callbacks));
  }
  scan_.setInterval(deps.scanMs);
  connect(&scan_, &QTimer::timeout, this, &LiveWall::scanNow);
}

LiveWall::~LiveWall() = default;

LiveWall* LiveWall::create(QQmlEngine*, QJSEngine*) { return new LiveWall(nullptr); }

void LiveWall::bump() {
  ++revision_;
  emit revisionChanged();
}

void LiveWall::setPauseWhenCovered(bool value) {
  if (value == pauseWhenCovered_) return;
  pauseWhenCovered_ = value;
  bump();
}

void LiveWall::setPauseOnBattery(bool value) {
  if (value == pauseOnBattery_) return;
  pauseOnBattery_ = value;
  bump();
}

std::uintptr_t LiveWall::monitorOf(QWindow* window) const {
  if (!layer_ || !window) return 0;
  return layer_->monitorOf(static_cast<std::uintptr_t>(window->winId()));
}

bool LiveWall::attach(QWindow* window) {
  if (!window || !available_ || !layer_) return false;
  const auto handle = static_cast<std::uintptr_t>(window->winId());
  const std::uintptr_t monitor = monitorOf(window);
  const bool ok = monitor != 0 && layer_->attach(handle, monitor);
  if (!ok) qWarning() << "livewall: could not put a window in the desktop layer";
  const bool known = entries_.count(window) != 0;
  Entry& entry = entries_[window];
  entry.window = window;
  entry.monitor = monitor;
  entry.covered = pauseWhenCovered_ && monitor && layer_->covered(monitor);
  if (!known)
    connect(window, &QObject::destroyed, this, [this, window] { entries_.erase(window); });
  if (!scan_.isActive()) scan_.start();
  bump();
  return ok;
}

void LiveWall::detach(QWindow* window) {
  if (!window) return;
  entries_.erase(window);
  if (layer_) layer_->detach(static_cast<std::uintptr_t>(window->winId()));
  if (entries_.empty()) scan_.stop();
  bump();
}

bool LiveWall::paused(QWindow* window) const {
  PauseInputs in;
  in.locked = locked();
  in.displayOff = displayOff();
  in.onBattery = onBattery();
  in.pauseOnBattery = pauseOnBattery_;
  in.busy = busy_;
  in.pauseWhenCovered = pauseWhenCovered_;
  const auto found = entries_.find(window);
  in.covered = found != entries_.end() && found->second.covered;
  return shouldPause(in);
}

QString LiveWall::mediaKind(const QString& path) const { return waku::livewall::mediaKind(path); }

void LiveWall::reattachAll() {
  if (!layer_) return;
  std::vector<QPointer<QWindow>> gone;
  for (auto& [window, entry] : entries_) {
    if (!entry.window) continue;
    if (!layer_->exists(static_cast<std::uintptr_t>(entry.window->winId()))) {
      gone.push_back(entry.window);
      continue;
    }
    entry.monitor = monitorOf(entry.window);
    if (entry.monitor)
      layer_->attach(static_cast<std::uintptr_t>(entry.window->winId()), entry.monitor);
  }
  // Explorer destroyed these along with the WorkerW they were in. Hidden and shown again they get
  // a new native window, and whoever shows them (DesktopWindow) attaches that. Not from here:
  // hiding one takes it out of entries_.
  for (const QPointer<QWindow>& window : gone) {
    QMetaObject::invokeMethod(
        this,
        [window] {
          if (!window) return;
          window->destroy();
          window->setVisible(true);
        },
        Qt::QueuedConnection);
  }
  bump();
}

void LiveWall::scanNow() {
  if (!layer_) return;
  bool changed = false;
  bool lost = false;
  for (auto it = entries_.begin(); it != entries_.end();) {
    Entry& entry = it->second;
    if (!entry.window) {
      it = entries_.erase(it);
      continue;
    }
    if (!layer_->attached(static_cast<std::uintptr_t>(entry.window->winId()))) lost = true;
    const bool covered = pauseWhenCovered_ && entry.monitor && layer_->covered(entry.monitor);
    if (covered != entry.covered) {
      entry.covered = covered;
      changed = true;
    }
    ++it;
  }
  const bool busy = layer_->busy();
  if (busy != busy_) {
    busy_ = busy;
    changed = true;
  }
  if (entries_.empty()) scan_.stop();
  if (lost)
    reattachAll();
  else if (changed)
    bump();
}

}  // namespace waku::livewall
