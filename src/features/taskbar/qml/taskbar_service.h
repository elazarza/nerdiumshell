#pragma once

#include <QtQml/qqmlregistration.h>

#include <QHash>
#include <QImage>
#include <QObject>
#include <QQuickImageProvider>
#include <QString>
#include <QStringList>
#include <QThreadPool>
#include <functional>
#include <map>
#include <memory>
#include <mutex>
#include <optional>
#include <set>
#include <vector>

#include "features/taskbar/pin_store.h"
#include "features/taskbar/pin_support.h"
#include "features/taskbar/taskbar_icons.h"
#include "features/taskbar/window_system.h"
#include "features/taskbar/window_tracker.h"
#include "kernel/qt/sealed_singleton.h"

class QQmlEngine;
class QJSEngine;
class QWindow;

namespace waku::taskbar {

// One window the tracker reports, as the service keeps it.
struct TaskbarWindow {
  WindowHandle hwnd = 0;
  WindowInfo info;  // including isActive and isFlashing as of the last tracker signal
  std::optional<QString> uniqueId;  // the app's pin id, read once when the window appears
  bool minimized = false;
};

// The loaded icon of every key, for WindowIconProvider. TaskbarService writes it on the GUI thread;
// the provider reads it on whatever thread Qt calls it (the pixmap reader thread when the Image is
// asynchronous). Shared, so a provider that outlives the service reads an empty store.
class WindowIconStore {
 public:
  void set(WindowHandle key, const QImage& image) {
    std::lock_guard lock(mutex_);
    images_.insert(key, image);
  }
  void remove(WindowHandle key) {
    std::lock_guard lock(mutex_);
    images_.remove(key);
  }
  void clear() {
    std::lock_guard lock(mutex_);
    images_.clear();
  }
  // Null when not loaded. QImage is implicitly shared, so the copy is cheap.
  QImage image(WindowHandle key) const {
    std::lock_guard lock(mutex_);
    return images_.value(key);
  }

 private:
  mutable std::mutex mutex_;
  QHash<WindowHandle, QImage> images_;
};

// The windows of the desktop and the pinned apps, shared by every Taskbar widget of a `waku`
// run (Python's shared TaskbarWindowManager and PinManager). Owns the WindowTracker, the PinStore
// (taskbar_pinned.json, shared with the Widgets build) and the window icons, and performs the
// actions a button needs: focus, close, pin, launch. `TaskbarModel` turns its state into rows.
// Registers the image://windowicon provider on the engine that creates it.
//
// Threads: GUI thread only, except TaskbarIcons, which loads icons on its own one-thread pool and
// returns results as queued signals; it is joined when this object is destroyed.
//
// `available` is false when no tracker can run (not a live desktop, or "taskbar" disabled in
// kernel/qt/live_desktop.h); the pinned apps still show and launch.
class TaskbarService : public QObject {
  Q_OBJECT
  QML_ELEMENT
  QML_SINGLETON
  QML_EXTENDED(waku::kernel::SealedSingleton)
  Q_PROPERTY(bool available READ available CONSTANT FINAL)
  Q_PROPERTY(QString unavailableReason READ unavailableReason CONSTANT FINAL)

 public:
  // Everything a test replaces. A null `system` or `pins` is the real Win32 one.
  struct Deps {
    std::shared_ptr<WindowSystem> system;
    std::shared_ptr<PinSupport> pins;
    std::unique_ptr<TrackerHooks> hooks;  // none in tests: events are fed by hand
    // The process-lifetime progress cache; none in tests: the tracker makes its own.
    std::shared_ptr<ProgressCache> progress;
    QString pinFile;  // empty: PinStore::defaultFile()
    bool asyncIcons = true;
    bool trackerAvailable = true;
    QString unavailableReason;
  };

  // Real: the Win32 tracker; unavailable on the offscreen platform. Deliberately not
  // default-constructible: Qt uses a singleton's default constructor in preference to create(),
  // and create() must run to register the image provider.
  explicit TaskbarService(QObject* parent);
  explicit TaskbarService(Deps deps, QObject* parent = nullptr);
  ~TaskbarService() override;

  // QML_SINGLETON factory: builds the real one (or the test one) and registers the provider.
  static TaskbarService* create(QQmlEngine* engine, QJSEngine*);
  // Tests: create() builds the singleton with this factory instead of the real one.
  static void setFactoryForTests(std::function<std::unique_ptr<TaskbarService>()> factory);

  bool available() const { return tracker_ != nullptr; }
  QString unavailableReason() const { return reason_; }

  // Starts the tracker on this bar window's handle (the shell hook needs a top-level window),
  // once; later calls and a null window do nothing.
  Q_INVOKABLE void attach(QWindow* window);
  // A widget with showOnlyVisible=false keeps cloaked windows (Python only ever raises this).
  void keepCloakedTasks(bool keep);

  const std::vector<TaskbarWindow>& windows() const { return windows_; }
  const TaskbarWindow* window(WindowHandle hwnd) const;
  waku::taskbar::PinStore& pinStore() { return *pinStore_; }
  const std::shared_ptr<WindowSystem>& system() const { return system_; }

  // --- icons
  // Large enough for a dock icon magnified on a high-DPI screen (40 px x 1.5 x 150 %); the widgets
  // draw it smaller with mipmaps.
  static constexpr int kIconSize = 128;
  // The icon of a window, or of a pinned app that does not run when `key` is a pseudo handle;
  // null while it loads (asynchronous loads bump the revision and emit changed()).
  // GUI thread only (it starts loads); TaskbarModel calls it for every row.
  QImage iconImage(WindowHandle key);
  int iconRevision(WindowHandle key) const;
  // What iconImage() has loaded, readable from any thread.
  std::shared_ptr<const WindowIconStore> iconStore() const { return iconStore_; }

  // --- pseudo handles of pinned apps that do not run
  static bool isPseudo(WindowHandle key) { return (key >> 63) != 0; }
  WindowHandle pseudoFor(const QString& uniqueId);

  // --- actions (nothing here throws)
  // Focus: restore when minimised, minimise when already active, else bring to the front.
  void activate(WindowHandle hwnd);
  // Brings the window up (restored when minimised) and never minimises it: a drag held over its
  // button.
  void raise(WindowHandle hwnd);
  // The window after the active one among `members` (the first when none is active).
  void cycle(const std::vector<WindowHandle>& members);
  void closeWindow(WindowHandle hwnd);
  void launchPinned(const QString& uniqueId);
  // Starts the app `uniqueId` again (a new window), with `files` to open when given. `sample` is
  // one of its windows (0 for a pinned app that does not run), for finding how to start it.
  void launchApp(const QString& uniqueId, WindowHandle sample, const QStringList& files = {});
  // The documents in the app's jump list, recent first.
  std::vector<RecentItem> recentItems(const QString& uniqueId, int max) const;
  // The app's name, as its Start menu shortcut has it (not a window title).
  QString appName(const QString& uniqueId, WindowHandle sample) const;
  // The app's jump list; `sample` is one of its windows (0 for a pinned app that does not run).
  JumpList jumpList(const QString& uniqueId, WindowHandle sample, int maxRecent) const;
  // The jump list and name of an app as last read (empty until the first read is in), starting a
  // read in the background when there is none or it is older than a few seconds;
  // jumpListReady(uniqueId) tells when a fresh one is in. Reading costs up to a second or two
  // (the list files, each entry, the app's shortcut), so a menu opens at once and fills in.
  struct JumpEntry {
    JumpList list;
    QString appName;
    qint64 readAt = 0;  // ms since the epoch; 0: never read
  };
  JumpEntry cachedJumpList(const QString& uniqueId, WindowHandle sample, int maxRecent);
  // Starts a background read unless one is running or the last is recent (hovering an icon
  // warms its menu).
  void refreshJumpList(const QString& uniqueId, WindowHandle sample, int maxRecent);
  // Runs an entry of it: a document opens with the app, a task runs.
  void runJumpItem(const QString& uniqueId, WindowHandle sample, const JumpItem& item);
  // Pins the app of this window after the existing pinned apps.
  void pinWindow(WindowHandle hwnd);
  void unpinApp(const QString& uniqueId);
  // A divider ("divider:<uuid>") in the pinned order right after `afterUniqueId` (at the end when
  // that is not pinned).
  void addDivider(const QString& afterUniqueId);
  // Moves a pinned app or divider in the pinned order: right before `beforeUniqueId`, or to the end
  // when that is empty or not pinned.
  void movePin(const QString& uniqueId, const QString& beforeUniqueId);

  WindowTracker* tracker() const { return tracker_; }

 signals:
  // Windows, activity, minimise state, pins or icons changed: models recompute. Emitted once per
  // event-loop turn, however many updates came in.
  void changed();
  // A background read of the app's jump list is in (cachedJumpList has it).
  void jumpListReady(const QString& uniqueId);

 private:
  void init(Deps deps);
  void onAdded(WindowHandle hwnd, const WindowInfo& info);
  void onRemoved(WindowHandle hwnd);
  void onUpdated(WindowHandle hwnd, const WindowInfo& info);
  void onMinimizeChanged(WindowHandle hwnd, bool minimized);
  void onIconsChanged();
  void scheduleChanged();
  TaskbarWindow* find(WindowHandle hwnd);
  void bringToForeground(WindowHandle hwnd, bool minimizeWhenActive = true);

  struct IconEntry {
    QImage image;
    int revision = 0;
  };

  std::shared_ptr<WindowSystem> system_;
  std::shared_ptr<PinSupport> pins_;
  // PinSupport's metadata calls keep a cache: one caller at a time (the GUI thread or the
  // jump-list reader).
  std::shared_ptr<std::mutex> pinsMutex_ = std::make_shared<std::mutex>();
  std::map<QString, JumpEntry> jumpCache_;
  std::set<QString> jumpReading_;
  QThreadPool jumpPool_;
  WindowTracker* tracker_ = nullptr;  // child of this; null when unavailable
  waku::taskbar::PinStore* pinStore_ = nullptr;
  waku::taskbar::TaskbarIcons* icons_ = nullptr;
  QString reason_;
  bool changePending_ = false;
  std::vector<TaskbarWindow> windows_;  // in the order the windows first appeared
  std::map<WindowHandle, IconEntry> iconCache_;
  std::shared_ptr<WindowIconStore> iconStore_ = std::make_shared<WindowIconStore>();
  std::map<QString, WindowHandle> pseudoByUniqueId_;
  std::map<WindowHandle, QString> uniqueIdByPseudo_;
};

// image://windowicon/<key>/<revision>: the 32 px icon of a window (or pinned app) key. The
// revision only busts QML's image cache. Qt calls requestImage on the GUI thread for a synchronous
// Image and on its pixmap reader thread for `asynchronous: true`, so the provider never touches
// the service and never starts a load: it reads the shared WindowIconStore. The model asks the
// service for every row's icon first, and a finished load bumps the revision in the url.
class WindowIconProvider : public QQuickImageProvider {
 public:
  explicit WindowIconProvider(TaskbarService* service);
  QImage requestImage(const QString& id, QSize* size, const QSize& requestedSize) override;

 private:
  std::shared_ptr<const WindowIconStore> store_;
};

}  // namespace waku::taskbar
