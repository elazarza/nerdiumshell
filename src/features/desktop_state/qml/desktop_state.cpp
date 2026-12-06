#include "features/desktop_state/qml/desktop_state.h"

#include <QTimer>
#include <QVariantMap>
#include <cmath>
#include <utility>

#include "kernel/qt/live_desktop.h"

namespace waku::desktop_state {

DesktopState::DesktopState(QObject* parent)
    : DesktopState(kernel::liveDesktop() ? createSystemDesktopProbe() : nullptr, parent) {}

DesktopState::DesktopState(std::unique_ptr<DesktopProbe> probe, QObject* parent)
    : QObject(parent), probe_(std::move(probe)) {
  timer_.setInterval(kIdlePollIntervalMs);
  // A destroyed QML binding does not call disconnectNotify, so the tick also checks that a signal
  // is still connected. QML keeps a conservative per-signal mask, so once a binding has observed a
  // signal the timer runs until the singleton is destroyed; C++ connections stop it precisely.
  // The tick also drops back to the slow interval when only the idle time is still observed.
  connect(&timer_, &QTimer::timeout, this, [this] {
    poll(true);
    if (!observed()) {
      timer_.stop();
      return;
    }
    const int interval = wantedIntervalMs();
    if (timer_.interval() != interval) timer_.setInterval(interval);
  });
  poll(false);
}

DesktopState::~DesktopState() = default;

bool DesktopState::capsLock() {
  freshen();
  return keys_.caps;
}

bool DesktopState::numLock() {
  freshen();
  return keys_.num;
}

bool DesktopState::scrollLock() {
  freshen();
  return keys_.scroll;
}

QString DesktopState::keyboardLayout() {
  freshen();
  return layout_.shortName;
}

QString DesktopState::keyboardLayoutName() {
  freshen();
  return layout_.displayName;
}

QString DesktopState::keyboardLayoutId() {
  freshen();
  return layout_.id;
}

int DesktopState::idleSeconds() {
  freshen();
  return idleSeconds_;
}

void DesktopState::refresh() { poll(true); }

QVariantList DesktopState::keyboardLayouts() const {
  QVariantList result;
  if (!probe_) return result;
  for (const KeyboardLayoutInfo& info : probe_->keyboardLayouts()) {
    result.append(QVariantMap{{QStringLiteral("id"), info.id},
                              {QStringLiteral("shortName"), info.shortName},
                              {QStringLiteral("displayName"), info.displayName}});
  }
  return result;
}

bool DesktopState::setKeyboardLayout(const QString& id) {
  if (!probe_ || !probe_->activateKeyboardLayout(id)) return false;
  // The target app switches when it handles the posted request; read again shortly after.
  for (int delay : {60, 250}) {
    QTimer::singleShot(delay, this, [this] { poll(true); });
  }
  return true;
}

bool DesktopState::nextKeyboardLayout() {
  if (!probe_) return false;
  const std::vector<KeyboardLayoutInfo> layouts = probe_->keyboardLayouts();
  if (layouts.size() < 2) return false;
  const QString current = probe_->keyboardLayout().id;
  size_t next = 0;
  for (size_t i = 0; i < layouts.size(); ++i) {
    if (layouts[i].id == current) next = (i + 1) % layouts.size();
  }
  return setKeyboardLayout(layouts[next].id);
}

void DesktopState::freshen() {
  if (!timer_.isActive()) poll(false);
}

void DesktopState::poll(bool emitSignals) {
  if (!probe_) return;
  const LockKeys keys = probe_->lockKeys();
  const KeyboardLayoutInfo layout = probe_->keyboardLayout();
  const int idle = static_cast<int>(std::floor(probe_->idleSeconds().value_or(0.0)));
  const LockKeys oldKeys = std::exchange(keys_, keys);
  const bool layoutChanged = layout != layout_;
  layout_ = layout;
  const bool idleChanged = idle != idleSeconds_;
  idleSeconds_ = idle;
  if (!emitSignals) return;
  if (keys.caps != oldKeys.caps) emit capsLockChanged();
  if (keys.num != oldKeys.num) emit numLockChanged();
  if (keys.scroll != oldKeys.scroll) emit scrollLockChanged();
  if (layoutChanged) emit keyboardLayoutChanged();
  if (idleChanged) emit idleSecondsChanged();
}

bool DesktopState::observed() const {
  return fastObserved() ||
         isSignalConnected(QMetaMethod::fromSignal(&DesktopState::idleSecondsChanged));
}

// Lock keys and the layout can change at any moment, so they need the fast poll. The idle time
// changes at most once per second.
bool DesktopState::fastObserved() const {
  for (const QMetaMethod& signal :
       {QMetaMethod::fromSignal(&DesktopState::capsLockChanged),
        QMetaMethod::fromSignal(&DesktopState::numLockChanged),
        QMetaMethod::fromSignal(&DesktopState::scrollLockChanged),
        QMetaMethod::fromSignal(&DesktopState::keyboardLayoutChanged)}) {
    if (isSignalConnected(signal)) return true;
  }
  return false;
}

int DesktopState::wantedIntervalMs() const {
  return fastObserved() ? kPollIntervalMs : kIdlePollIntervalMs;
}

// connectNotify and disconnectNotify run on the thread that connects or disconnects, so the work
// is queued to this object's thread.
void DesktopState::connectNotify(const QMetaMethod&) {
  QMetaObject::invokeMethod(this, [this] { updatePolling(); }, Qt::QueuedConnection);
}

void DesktopState::disconnectNotify(const QMetaMethod&) {
  QMetaObject::invokeMethod(this, [this] { updatePolling(); }, Qt::QueuedConnection);
}

void DesktopState::updatePolling() {
  if (!probe_) return;
  const bool watch = observed();
  if (watch && !timer_.isActive()) {
    poll(true);
    timer_.start(wantedIntervalMs());
  } else if (!watch && timer_.isActive()) {
    timer_.stop();
  } else if (watch && timer_.interval() != wantedIntervalMs()) {
    timer_.setInterval(wantedIntervalMs());
  }
}

}  // namespace waku::desktop_state
