#include "features/taskbar/qml/taskbar_service.h"

#include <QCoreApplication>
#include <QDateTime>
#include <QDebug>
#include <QJsonObject>
#include <QPointer>
#include <QQmlEngine>
#include <QTimer>
#include <QUuid>
#include <QWindow>
#include <algorithm>
#include <exception>
#include <utility>

#include "kernel/qt/live_desktop.h"

namespace waku::taskbar {
namespace {

std::function<std::unique_ptr<TaskbarService>()>& testFactory() {
  static std::function<std::unique_ptr<TaskbarService>()> factory;
  return factory;
}

// Runs `fn`, logging instead of letting anything escape into Qt.
template <typename Fn>
void guarded(const char* what, Fn&& fn) {
  try {
    fn();
  } catch (const std::exception& error) {
    qWarning().noquote() << "Taskbar:" << what << "failed:" << error.what();
  } catch (...) {
    qWarning().noquote() << "Taskbar:" << what << "failed";
  }
}

constexpr WindowHandle kPseudoBase = WindowHandle(1) << 63;

// Applications cache the progress receiver they found once (Windows Terminal, per window, when it
// is made), so it lives as long as the process: a reload deletes the Taskbar service and makes a
// new one, and a receiver that went with it would leave every running application sending into a
// window that no longer exists. Stopped when the application quits.
struct SharedProgress {
  std::shared_ptr<ProgressCache> cache;
  std::unique_ptr<ProgressReceiver> receiver;
};

std::shared_ptr<ProgressCache> sharedProgress() {
  static SharedProgress* shared = nullptr;
  if (shared) return shared->cache;
  auto cache = std::make_shared<ProgressCache>();
  auto receiver = makeWin32ProgressReceiver(cache);
  if (!receiver) return cache;
  shared = new SharedProgress{cache, std::move(receiver)};
  QObject::connect(QCoreApplication::instance(), &QCoreApplication::aboutToQuit,
                   QCoreApplication::instance(), [] { delete std::exchange(shared, nullptr); });
  return cache;
}

}  // namespace

TaskbarService::TaskbarService(QObject* parent) : QObject(parent) {
  Deps deps;
  if (kernel::capabilityDisabled(QStringLiteral("taskbar"))) {
    deps.trackerAvailable = false;
    deps.unavailableReason = QStringLiteral("taskbar unavailable: disabled by --no-taskbar");
  } else if (!kernel::liveDesktop()) {
    deps.trackerAvailable = false;
    deps.unavailableReason = QStringLiteral("taskbar unavailable: offscreen platform");
  } else {
    deps.hooks = makeWin32TrackerHooks();
    deps.progress = sharedProgress();
  }
  init(std::move(deps));
}

TaskbarService::TaskbarService(Deps deps, QObject* parent) : QObject(parent) {
  init(std::move(deps));
}

TaskbarService::~TaskbarService() {
  jumpPool_.clear();
  jumpPool_.waitForDone();
  if (tracker_) tracker_->stop();
  iconStore_->clear();
}

void TaskbarService::init(Deps deps) {
  reason_ = std::move(deps.unavailableReason);
  system_ = deps.system ? std::move(deps.system) : makeWin32WindowSystem();
  pins_ = deps.pins ? std::move(deps.pins) : makeWin32PinSupport();
  pinStore_ = new waku::taskbar::PinStore(
      deps.pinFile.isEmpty() ? waku::taskbar::PinStore::defaultFile() : deps.pinFile, this);
  pinStore_->load();
  // A pin file that another program holds at sign-in: read it again shortly, so the pinned apps
  // appear (a minute at most; any pin action also retries).
  if (pinStore_->unreadable()) {
    auto* retry = new QTimer(this);
    retry->setInterval(1000);
    connect(retry, &QTimer::timeout, this, [this, retry, tries = 0]() mutable {
      pinStore_->load();
      if (!pinStore_->unreadable() || ++tries >= 60) {
        retry->deleteLater();
        scheduleChanged();
      }
    });
    retry->start();
  }
  icons_ = new waku::taskbar::TaskbarIcons(system_, deps.asyncIcons, this);
  connect(icons_, &waku::taskbar::TaskbarIcons::iconsChanged, this,
          [this] { guarded("icons", [&] { onIconsChanged(); }); });
  connect(pinStore_, &waku::taskbar::PinStore::pinnedAppsChanged, this,
          [this] { scheduleChanged(); });

  if (!deps.trackerAvailable) return;
  tracker_ = new WindowTracker(system_, std::move(deps.hooks), this);
  tracker_->setProgress(std::move(deps.progress));
  connect(tracker_, &WindowTracker::windowAdded, this,
          [this](WindowHandle hwnd, const WindowInfo& info) {
            guarded("window added", [&] { onAdded(hwnd, info); });
          });
  connect(tracker_, &WindowTracker::windowRemoved, this,
          [this](WindowHandle hwnd, const WindowInfo&) {
            guarded("window removed", [&] { onRemoved(hwnd); });
          });
  connect(tracker_, &WindowTracker::windowUpdated, this,
          [this](WindowHandle hwnd, const WindowInfo& info) {
            guarded("window updated", [&] { onUpdated(hwnd, info); });
          });
  connect(tracker_, &WindowTracker::windowMonitorChanged, this,
          [this](WindowHandle hwnd, const WindowInfo& info) {
            guarded("window monitor", [&] { onUpdated(hwnd, info); });
          });
  connect(tracker_, &WindowTracker::windowMinimizeChanged, this,
          [this](WindowHandle hwnd, bool minimized) {
            guarded("window minimize", [&] { onMinimizeChanged(hwnd, minimized); });
          });
  connect(tracker_, &WindowTracker::windowProgressChanged, this,
          [this](WindowHandle hwnd, const WindowProgress& progress) {
            guarded("window progress", [&] {
              if (TaskbarWindow* w = find(hwnd)) {
                w->info.progress = progress;
                scheduleChanged();
              }
            });
          });
}

TaskbarService* TaskbarService::create(QQmlEngine* engine, QJSEngine*) {
  // The engine owns the returned singleton and deletes its providers first.
  TaskbarService* service = nullptr;
  if (testFactory()) service = testFactory()().release();
  if (!service) service = new TaskbarService(nullptr);
  if (engine) {
    engine->addImageProvider(QStringLiteral("windowicon"), new WindowIconProvider(service));
  }
  return service;
}

void TaskbarService::setFactoryForTests(std::function<std::unique_ptr<TaskbarService>()> factory) {
  testFactory() = std::move(factory);
}

void TaskbarService::attach(QWindow* window) {
  if (!tracker_ || !window || tracker_->isInitialized()) return;
  guarded("attach", [&] {
    if (!tracker_->start(static_cast<WindowHandle>(window->winId())))
      qWarning() << "Taskbar could not start the window tracker; it will stay empty";
  });
}

void TaskbarService::keepCloakedTasks(bool keep) {
  if (tracker_) tracker_->keepCloakedTasks(keep);
}

const TaskbarWindow* TaskbarService::window(WindowHandle hwnd) const {
  for (const TaskbarWindow& w : windows_) {
    if (w.hwnd == hwnd) return &w;
  }
  return nullptr;
}

TaskbarWindow* TaskbarService::find(WindowHandle hwnd) {
  for (TaskbarWindow& w : windows_) {
    if (w.hwnd == hwnd) return &w;
  }
  return nullptr;
}

// --- tracker signals

void TaskbarService::onAdded(WindowHandle hwnd, const WindowInfo& info) {
  if (TaskbarWindow* existing = find(hwnd)) {
    existing->info = info;
    scheduleChanged();
    return;
  }
  // For Explorer windows appUniqueId makes out-of-process COM calls, and the GUI thread's STA
  // pumps messages while it waits: a nested onAdded/onUpdated/onRemoved for this very window can
  // run inside the call. So look again afterwards instead of trusting the find() above.
  std::optional<QString> uniqueId = system_->appUniqueId(info);
  const bool minimized = system_->isIconic(hwnd);
  if (TaskbarWindow* nested = find(hwnd)) {
    if (!nested->uniqueId) nested->uniqueId = std::move(uniqueId);
  } else if (system_->isWindow(hwnd)) {  // it may have closed meanwhile
    TaskbarWindow w;
    w.hwnd = hwnd;
    w.info = info;
    w.uniqueId = std::move(uniqueId);
    w.minimized = minimized;
    windows_.push_back(std::move(w));
  }
  scheduleChanged();
}

void TaskbarService::onRemoved(WindowHandle hwnd) {
  const auto it = std::find_if(windows_.begin(), windows_.end(),
                               [hwnd](const TaskbarWindow& w) { return w.hwnd == hwnd; });
  if (it == windows_.end()) return;
  windows_.erase(it);
  iconCache_.erase(hwnd);
  iconStore_->remove(hwnd);
  icons_->forget(hwnd);  // the handle may be reused
  scheduleChanged();
}

void TaskbarService::onUpdated(WindowHandle hwnd, const WindowInfo& info) {
  TaskbarWindow* w = find(hwnd);
  if (!w) {
    onAdded(hwnd, info);
    return;
  }
  w->info = info;
  // A focused window is not minimised.
  if (info.isActive) w->minimized = false;
  scheduleChanged();
}

void TaskbarService::onMinimizeChanged(WindowHandle hwnd, bool minimized) {
  TaskbarWindow* w = find(hwnd);
  if (!w || w->minimized == minimized) return;
  w->minimized = minimized;
  scheduleChanged();
}

// One changed() per event-loop turn: an activation updates the old and the new window, and the
// models rebuild every row on each emission.
void TaskbarService::scheduleChanged() {
  if (changePending_) return;
  changePending_ = true;
  QTimer::singleShot(0, this, [this] {
    changePending_ = false;
    emit changed();
  });
}

// --- icons

QImage TaskbarService::iconImage(WindowHandle key) {
  IconEntry& entry = iconCache_[key];
  if (!entry.image.isNull()) return entry.image;
  // The loader's cached image itself: shared, not copied through a QPixmap and back.
  QImage image;
  try {
    if (isPseudo(key)) {
      const auto id = uniqueIdByPseudo_.find(key);
      if (id != uniqueIdByPseudo_.end()) {
        const QString uniqueId = id->second;
        const PinMetadata metadata{pinStore_->title(uniqueId), pinStore_->shortcutPath(uniqueId)};
        const std::shared_ptr<PinSupport> pins = pins_;
        image = icons_->imageFor(key, kIconSize, 1.0, [pins, uniqueId, metadata](int size) {
          return waku::taskbar::loadPinnedIcon(*pins, uniqueId, metadata, size);
        });
      }
    } else {
      image = icons_->image(key, kIconSize, 1.0);
    }
  } catch (const std::exception& error) {
    qDebug().noquote() << "Taskbar: icon of" << key << "failed:" << error.what();
  }
  if (!image.isNull()) {
    entry.image = image;
    ++entry.revision;
    iconStore_->set(key, entry.image);
  }
  return entry.image;
}

int TaskbarService::iconRevision(WindowHandle key) const {
  const auto found = iconCache_.find(key);
  return found == iconCache_.end() ? 0 : found->second.revision;
}

void TaskbarService::onIconsChanged() {
  bool any = false;
  for (auto& [key, entry] : iconCache_) {
    if (!entry.image.isNull()) continue;
    const int before = entry.revision;
    iconImage(key);
    any = any || entry.revision != before;
  }
  if (any) scheduleChanged();
}

WindowHandle TaskbarService::pseudoFor(const QString& uniqueId) {
  const auto found = pseudoByUniqueId_.find(uniqueId);
  if (found != pseudoByUniqueId_.end()) return found->second;
  const WindowHandle pseudo = kPseudoBase | (pseudoByUniqueId_.size() + 1);
  pseudoByUniqueId_[uniqueId] = pseudo;
  uniqueIdByPseudo_[pseudo] = uniqueId;
  return pseudo;
}

// --- actions

void TaskbarService::activate(WindowHandle hwnd) {
  if (isPseudo(hwnd)) return;
  bringToForeground(hwnd);
}

void TaskbarService::raise(WindowHandle hwnd) {
  if (isPseudo(hwnd)) return;
  bringToForeground(hwnd, false);
}

// Port of TaskbarWidget::bringToForeground without the preview and flash timers.
void TaskbarService::bringToForeground(WindowHandle hwnd, bool minimizeWhenActive) {
  guarded("activate", [&] {
    if (!system_->isWindow(hwnd)) return;
    const auto [base, focusTarget] = system_->resolveBaseAndFocus(hwnd);
    const TaskbarWindow* tracked = window(base);
    const bool isActive = (tracked && tracked->info.isActive) || system_->isOwnerRootActive(base);

    if (system_->isIconic(base)) {
      system_->restoreWindow(base);
      system_->setForeground(base);
      const WindowHandle target = focusTarget ? focusTarget : base;
      QPointer<TaskbarService> self(this);
      QTimer::singleShot(0, this, [self, target] {
        if (self) guarded("focus", [&] { self->system_->setForeground(target); });
      });
      return;
    }
    if (isActive) {
      if (minimizeWhenActive && system_->canMinimize(hwnd)) system_->minimizeWindow(base);
      return;
    }
    system_->showWindow(base);
    system_->setForeground(base);
  });
}

void TaskbarService::cycle(const std::vector<WindowHandle>& members) {
  if (members.empty()) return;
  int active = -1;
  for (size_t i = 0; i < members.size(); ++i) {
    const TaskbarWindow* w = window(members[i]);
    if (w && w->info.isActive) {
      active = static_cast<int>(i);
      break;
    }
  }
  activate(members[static_cast<size_t>(active + 1) % members.size()]);
}

void TaskbarService::closeWindow(WindowHandle hwnd) {
  if (isPseudo(hwnd)) return;
  guarded("close", [&] {
    if (system_->isWindow(hwnd)) system_->closeApplication(hwnd, false);
  });
}

void TaskbarService::launchPinned(const QString& uniqueId) {
  guarded("launch", [&] {
    const PinMetadata metadata{pinStore_->title(uniqueId), pinStore_->shortcutPath(uniqueId)};
    pins_->launch(uniqueId, metadata, QString());
  });
}

void TaskbarService::launchApp(const QString& uniqueId, WindowHandle sample,
                               const QStringList& files) {
  if (uniqueId.isEmpty()) return;
  guarded("launch", [&] {
    PinMetadata metadata{pinStore_->title(uniqueId), pinStore_->shortcutPath(uniqueId)};
    const TaskbarWindow* w = sample ? window(sample) : nullptr;
    if (metadata.shortcutPath.isEmpty() && w) {
      const std::lock_guard lock(*pinsMutex_);
      metadata = pins_->resolveMetadata(w->info, uniqueId);
    }
    if (files.isEmpty())
      pins_->launch(uniqueId, metadata, QString());
    else
      pins_->openFiles(uniqueId, metadata, files);
  });
}

std::vector<RecentItem> TaskbarService::recentItems(const QString& uniqueId, int max) const {
  std::vector<RecentItem> items;
  guarded("recent", [&] { items = pins_->recentItems(uniqueId, max); });
  return items;
}

QString TaskbarService::appName(const QString& uniqueId, WindowHandle sample) const {
  QString name = pinStore_->title(uniqueId);
  const TaskbarWindow* w = sample ? window(sample) : nullptr;
  if (name.isEmpty() && w) {
    guarded("app name", [&] {
      const std::lock_guard lock(*pinsMutex_);
      name = pins_->resolveMetadata(w->info, uniqueId).title;
    });
    if (name.isEmpty()) name = w->info.title;
  }
  return name;
}

JumpList TaskbarService::jumpList(const QString& uniqueId, WindowHandle sample,
                                  int maxRecent) const {
  JumpList list;
  if (uniqueId.isEmpty()) return list;
  const TaskbarWindow* w = sample ? window(sample) : nullptr;
  const QString exe = w ? w->info.processPath : QString();
  guarded("jump list", [&] {
    QString shortcut = pinStore_->shortcutPath(uniqueId);
    const std::lock_guard lock(*pinsMutex_);
    if (shortcut.isEmpty() && w) shortcut = pins_->resolveMetadata(w->info, uniqueId).shortcutPath;
    list = pins_->jumpList(uniqueId, exe, shortcut, maxRecent);
  });
  return list;
}

TaskbarService::JumpEntry TaskbarService::cachedJumpList(const QString& uniqueId,
                                                         WindowHandle sample, int maxRecent) {
  refreshJumpList(uniqueId, sample, maxRecent);
  const auto found = jumpCache_.find(uniqueId);
  return found == jumpCache_.end() ? JumpEntry{} : found->second;
}

void TaskbarService::refreshJumpList(const QString& uniqueId, WindowHandle sample, int maxRecent) {
  if (uniqueId.isEmpty() || jumpReading_.count(uniqueId) != 0) return;
  const qint64 now = QDateTime::currentMSecsSinceEpoch();
  const auto cached = jumpCache_.find(uniqueId);
  if (cached != jumpCache_.end() && now - cached->second.readAt < 5000) return;
  jumpReading_.insert(uniqueId);

  const TaskbarWindow* w = sample ? window(sample) : nullptr;
  const std::optional<WindowInfo> info = w ? std::optional<WindowInfo>(w->info) : std::nullopt;
  const QString pinnedShortcut = pinStore_->shortcutPath(uniqueId);
  const QString pinnedTitle = pinStore_->title(uniqueId);
  const std::shared_ptr<PinSupport> pins = pins_;
  const std::shared_ptr<std::mutex> mutex = pinsMutex_;
  // The destructor waits for this pool, so `this` outlives the task; a result queued after the
  // service is gone is dropped with it.
  jumpPool_.start([this, pins, mutex, uniqueId, info, pinnedShortcut, pinnedTitle, maxRecent] {
    JumpEntry entry;
    try {
      const std::lock_guard lock(*mutex);
      QString shortcut = pinnedShortcut;
      QString name = pinnedTitle;
      if (info && (shortcut.isEmpty() || name.isEmpty())) {
        const PinMetadata metadata = pins->resolveMetadata(*info, uniqueId);
        if (shortcut.isEmpty()) shortcut = metadata.shortcutPath;
        if (name.isEmpty()) name = metadata.title;
      }
      if (name.isEmpty() && info) name = info->title;
      entry.appName = name;
      entry.list =
          pins->jumpList(uniqueId, info ? info->processPath : QString(), shortcut, maxRecent);
    } catch (const std::exception& error) {
      qWarning().noquote() << "Taskbar: jump list failed:" << error.what();
    }
    entry.readAt = QDateTime::currentMSecsSinceEpoch();
    QMetaObject::invokeMethod(
        this,
        [this, uniqueId, entry] {
          jumpReading_.erase(uniqueId);
          jumpCache_[uniqueId] = entry;
          emit jumpListReady(uniqueId);
        },
        Qt::QueuedConnection);
  });
}

void TaskbarService::runJumpItem(const QString& uniqueId, WindowHandle sample,
                                 const JumpItem& item) {
  if (item.document) {
    if (!item.path.isEmpty()) launchApp(uniqueId, sample, {item.path});
    return;
  }
  guarded("jump task", [&] { pins_->runJumpTask(item); });
}

void TaskbarService::pinWindow(WindowHandle hwnd) {
  guarded("pin", [&] {
    const TaskbarWindow* w = window(hwnd);
    if (!w || !w->uniqueId) {
      qWarning() << "Taskbar: cannot pin, the app could not be identified";
      return;
    }
    PinMetadata metadata;
    {
      const std::lock_guard lock(*pinsMutex_);
      metadata = pins_->resolveMetadata(w->info, *w->uniqueId);
    }
    if (metadata.title.isEmpty()) metadata.title = w->info.title;
    QJsonObject json{{QStringLiteral("title"), metadata.title}};
    if (!metadata.shortcutPath.isEmpty())
      json.insert(QStringLiteral("shortcut_path"), metadata.shortcutPath);
    pinStore_->load();
    // After the existing pinned apps, before the unpinned running ones.
    pinStore_->pin(*w->uniqueId, json, static_cast<int>(pinStore_->order().size()));
  });
}

void TaskbarService::addDivider(const QString& afterUniqueId) {
  guarded("divider", [&] {
    pinStore_->load();
    const QStringList& order = pinStore_->order();
    const int at = order.indexOf(afterUniqueId);
    const int position = at < 0 ? static_cast<int>(order.size()) : at + 1;
    const QString id =
        QStringLiteral("divider:") + QUuid::createUuid().toString(QUuid::WithoutBraces).left(8);
    pinStore_->pin(id, QJsonObject{{QStringLiteral("title"), QString()}}, position);
  });
}

void TaskbarService::movePin(const QString& uniqueId, const QString& beforeUniqueId) {
  guarded("move pin", [&] {
    pinStore_->load();
    QStringList order = pinStore_->order();
    if (!order.contains(uniqueId) || uniqueId == beforeUniqueId) return;
    order.removeAll(uniqueId);
    const int at = beforeUniqueId.isEmpty() ? -1 : order.indexOf(beforeUniqueId);
    order.insert(at < 0 ? order.size() : at, uniqueId);
    pinStore_->updateOrder(order);
  });
}

void TaskbarService::unpinApp(const QString& uniqueId) {
  guarded("unpin", [&] {
    pinStore_->load();
    pinStore_->unpin(uniqueId);
  });
}

// --- image provider

WindowIconProvider::WindowIconProvider(TaskbarService* service)
    : QQuickImageProvider(QQuickImageProvider::Image),
      store_(service ? service->iconStore() : nullptr) {}

QImage WindowIconProvider::requestImage(const QString& id, QSize* size,
                                        const QSize& /*requestedSize*/) {
  if (size) *size = QSize(0, 0);
  if (!store_) return {};
  bool ok = false;
  const WindowHandle key = id.section(QLatin1Char('/'), 0, 0).toULongLong(&ok);
  if (!ok) return {};
  const QImage image = store_->image(key);
  if (image.isNull()) return {};
  if (size) *size = image.size();
  return image;
}

}  // namespace waku::taskbar
