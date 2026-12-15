#pragma once

#include <QtQml/qqmlregistration.h>

#include <QObject>
#include <QPointer>
#include <QTimer>
#include <QWindow>
#include <functional>
#include <map>
#include <memory>

#include "features/livewall/desktop_layer.h"
#include "kernel/qt/sealed_singleton.h"

class QJSEngine;
class QQmlEngine;

namespace waku::livewall {

// The live wallpaper layer as a QML singleton (`waku.services.LiveWall`): puts windows in the
// desktop layer (above the wallpaper, below the desktop icons) and says when one should pause
// because nobody can see it, following github.com/elazarza/wallrotate:
//
// - attach(window) parents a window into the painting WorkerW over the screen it is on (use the
//   `DesktopWindow` widget, which does it). After Explorer restarts (the WorkerW is replaced), and
//   whenever a check finds a window out of its WorkerW, it is attached again.
// - paused(window) is true while the session is locked, the display is off, a fullscreen app or
//   presentation mode runs (SHQueryUserNotificationState), the PC is on battery with
//   `pauseOnBattery`, or (with `pauseWhenCovered`, default on) a window spans that screen's work
//   area. `revision` changes whenever any answer may have, so a binding such as
//   `LiveWall.revision >= 0 && LiveWall.paused(win)` follows it.
//
// The covered check walks the top-level windows a few times a second, and only while a window
// is attached; with none it does nothing. `available` is false off the live desktop (tests,
// offscreen), where attach() does nothing and nothing pauses but the user's choices.
//
// Threads: GUI thread.
class LiveWall : public QObject {
  Q_OBJECT
  QML_ELEMENT
  QML_SINGLETON
  QML_EXTENDED(waku::kernel::SealedSingleton)
  Q_PROPERTY(bool available READ available CONSTANT FINAL)
  Q_PROPERTY(int revision READ revision NOTIFY revisionChanged FINAL)
  Q_PROPERTY(bool locked READ locked NOTIFY revisionChanged FINAL)
  Q_PROPERTY(bool displayOff READ displayOff NOTIFY revisionChanged FINAL)
  Q_PROPERTY(bool onBattery READ onBattery NOTIFY revisionChanged FINAL)
  Q_PROPERTY(bool pauseWhenCovered READ pauseWhenCovered WRITE setPauseWhenCovered NOTIFY
                 revisionChanged FINAL)
  Q_PROPERTY(
      bool pauseOnBattery READ pauseOnBattery WRITE setPauseOnBattery NOTIFY revisionChanged FINAL)

 public:
  struct Deps {
    std::unique_ptr<DesktopLayer> layer;
    // Made with the callbacks the service passes; null: no session or power events.
    std::function<std::unique_ptr<SystemEvents>(SystemEventCallbacks)> events;
    bool available = true;
    int scanMs = 400;
  };
  explicit LiveWall(Deps deps, QObject* parent = nullptr);
  explicit LiveWall(QObject* parent = nullptr);
  ~LiveWall() override;

  static LiveWall* create(QQmlEngine* engine, QJSEngine*);

  bool available() const { return available_; }
  int revision() const { return revision_; }
  bool locked() const { return events_ && events_->locked(); }
  bool displayOff() const { return events_ && events_->displayOff(); }
  bool onBattery() const { return events_ && events_->onBattery(); }
  bool pauseWhenCovered() const { return pauseWhenCovered_; }
  void setPauseWhenCovered(bool value);
  bool pauseOnBattery() const { return pauseOnBattery_; }
  void setPauseOnBattery(bool value);

  // Puts `window` in the desktop layer over the screen it is on; false when that cannot be done.
  Q_INVOKABLE bool attach(QWindow* window);
  // Takes it out again (it becomes a hidden top-level window).
  Q_INVOKABLE void detach(QWindow* window);
  Q_INVOKABLE bool paused(QWindow* window) const;
  // "gif", "video", "image" or "" for a file path (live_wall_rules.h).
  Q_INVOKABLE QString mediaKind(const QString& path) const;

  // Tests: one round of the checks the timer runs.
  void scanNow();

 signals:
  void revisionChanged();

 private:
  struct Entry {
    QPointer<QWindow> window;
    std::uintptr_t monitor = 0;
    bool covered = false;
  };
  void bump();
  void reattachAll();
  std::uintptr_t monitorOf(QWindow* window) const;

  std::unique_ptr<DesktopLayer> layer_;
  std::unique_ptr<SystemEvents> events_;
  bool available_ = true;
  bool pauseWhenCovered_ = true;
  bool pauseOnBattery_ = false;
  bool busy_ = false;
  int revision_ = 0;
  std::map<QWindow*, Entry> entries_;
  QTimer scan_;
};

}  // namespace waku::livewall
