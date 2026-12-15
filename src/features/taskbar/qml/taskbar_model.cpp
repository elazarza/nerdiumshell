#include "features/taskbar/qml/taskbar_model.h"

#include <QCursor>
#include <QDebug>
#include <QDir>
#include <QUrl>
#include <QVariantMap>
#include <algorithm>
#include <exception>
#include <map>
#include <set>

namespace waku::taskbar {
namespace {

int progressPriority(ProgressState state) {
  switch (state) {
    case ProgressState::Error:
      return 0;
    case ProgressState::Paused:
      return 1;
    case ProgressState::Normal:
      return 2;
    case ProgressState::Indeterminate:
      return 3;
    default:
      return 4;
  }
}

QString progressName(ProgressState state) {
  switch (state) {
    case ProgressState::Indeterminate:
      return QStringLiteral("indeterminate");
    case ProgressState::Normal:
      return QStringLiteral("normal");
    case ProgressState::Error:
      return QStringLiteral("error");
    case ProgressState::Paused:
      return QStringLiteral("paused");
    default:
      return QStringLiteral("none");
  }
}

}  // namespace

TaskbarModel::TaskbarModel(QObject* parent) : QAbstractListModel(parent) {}

int TaskbarModel::rowCount(const QModelIndex& parent) const {
  return parent.isValid() ? 0 : static_cast<int>(rows_.size());
}

QHash<int, QByteArray> TaskbarModel::roleNames() const {
  return {
      {KeyRole, "key"},
      {TitleRole, "title"},
      {TooltipRole, "tooltip"},
      {IconUrlRole, "iconUrl"},
      {CountRole, "windowCount"},
      {PinnedRole, "pinned"},
      {DividerRole, "divider"},
      {RunningRole, "running"},
      {ActiveRole, "active"},
      {MinimizedRole, "minimized"},
      {FlashingRole, "flashing"},
      {UniqueIdRole, "uniqueId"},
      {ExeRole, "exe"},
      {ClassNameRole, "className"},
      {HwndRole, "hwnd"},
      {MonitorHandleRole, "monitorHandle"},
      {ProgressStateRole, "progressState"},
      {ProgressRole, "progress"},
  };
}

QVariant TaskbarModel::data(const QModelIndex& index, int role) const {
  if (!index.isValid() || index.row() < 0 || index.row() >= static_cast<int>(rows_.size()))
    return {};
  const Row& row = rows_[static_cast<size_t>(index.row())];
  switch (role) {
    case KeyRole:
      return row.key;
    case TitleRole:
      return row.title;
    case TooltipRole:
      return row.tooltip;
    case IconUrlRole:
      return row.iconUrl;
    case CountRole:
      return row.count;
    case DividerRole:
      return row.divider;
    case PinnedRole:
      return row.pinned;
    case RunningRole:
      return row.running;
    case ActiveRole:
      return row.active;
    case MinimizedRole:
      return row.minimized;
    case FlashingRole:
      return row.flashing;
    case UniqueIdRole:
      return row.uniqueId;
    case ExeRole:
      return row.exe;
    case ClassNameRole:
      return row.className;
    case HwndRole:
      return static_cast<qlonglong>(row.hwnd);
    case MonitorHandleRole:
      return static_cast<qlonglong>(row.monitor);
    case ProgressStateRole:
      return progressName(row.progress.state);
    case ProgressRole:
      return row.progress.value;
    default:
      return {};
  }
}

// --- properties

void TaskbarModel::setService(TaskbarService* service) {
  if (service_ == service) return;
  if (service_) disconnect(service_, nullptr, this, nullptr);
  service_ = service;
  if (service_) {
    connect(service_, &TaskbarService::changed, this, &TaskbarModel::rebuild);
    connect(service_, &TaskbarService::jumpListReady, this, [this](const QString& uniqueId) {
      for (int i = 0; i < rowCount(); ++i) {
        const Row* r = rowAt(i);
        if (r && r->uniqueId == uniqueId) emit jumpListChanged(i);
      }
    });
    service_->keepCloakedTasks(!showOnlyVisible_);
  }
  emit serviceChanged();
  setWindow(window_);
  rebuild();
}

void TaskbarModel::setWindow(QWindow* window) {
  if (window_ && window_ != window) disconnect(window_, nullptr, this, nullptr);
  const bool changed = window_ != window;
  window_ = window;
  if (window_ && changed) {
    connect(window_, &QWindow::screenChanged, this, [this] {
      updateMonitor();
      rebuild();
    });
  }
  if (changed) emit windowChanged();
  if (!window_ || !service_) return;
  // Later than the other properties of the widget: the tracker must know whether to keep cloaked
  // windows before it enumerates.
  QPointer<TaskbarModel> self(this);
  QMetaObject::invokeMethod(
      this,
      [self] {
        if (!self || !self->service_ || !self->window_) return;
        self->service_->keepCloakedTasks(!self->showOnlyVisible_);
        self->service_->attach(self->window_);
        self->updateMonitor();
        self->rebuild();
      },
      Qt::QueuedConnection);
}

#define TASKBAR_SETTER(Name, member, Type)   \
  void TaskbarModel::set##Name(Type value) { \
    if (member == value) return;             \
    member = value;                          \
    emit filterChanged();                    \
    rebuild();                               \
  }

TASKBAR_SETTER(Grouping, grouping_, bool)
TASKBAR_SETTER(StrictFiltering, strictFiltering_, bool)
TASKBAR_SETTER(IgnoreTitles, ignoreTitles_, const QStringList&)
TASKBAR_SETTER(IgnoreClasses, ignoreClasses_, const QStringList&)
TASKBAR_SETTER(IgnoreProcesses, ignoreProcesses_, const QStringList&)
#undef TASKBAR_SETTER

void TaskbarModel::setGroupBy(const QString& value) {
  const QString mode = value == QLatin1String("app") || value == QLatin1String("process")
                           ? value
                           : QStringLiteral("id");
  if (groupBy_ == mode) return;
  groupBy_ = mode;
  emit filterChanged();
  rebuild();
}

void TaskbarModel::setShowOnlyVisible(bool value) {
  if (showOnlyVisible_ == value) return;
  showOnlyVisible_ = value;
  if (service_) service_->keepCloakedTasks(!value);
  emit filterChanged();
  rebuild();
}

void TaskbarModel::setMonitorExclusive(bool value) {
  if (monitorExclusive_ == value) return;
  monitorExclusive_ = value;
  updateMonitor();
  emit filterChanged();
  rebuild();
}

void TaskbarModel::updateMonitor() {
  monitor_ = 0;
  if (!monitorExclusive_ || !service_ || !window_) return;
  try {
    monitor_ = service_->system()->monitorOfWindow(static_cast<WindowHandle>(window_->winId()));
  } catch (const std::exception& error) {
    qWarning().noquote() << "Taskbar: monitor of the bar failed:" << error.what();
  }
}

// --- rows

bool TaskbarModel::shownNow(WindowHandle hwnd) const {
  return std::any_of(rows_.begin(), rows_.end(), [hwnd](const Row& row) {
    return std::find(row.members.begin(), row.members.end(), hwnd) != row.members.end();
  });
}

// shouldShowWindow of TaskbarWidget.
bool TaskbarModel::visibleHere(const TaskbarWindow& w) const {
  const WindowInfo& info = w.info;
  if (info.title.trimmed().isEmpty()) return false;
  if (!info.processName) return false;
  if (ignoreTitles_.contains(info.title)) return false;
  if (ignoreClasses_.contains(info.className)) return false;
  if (ignoreProcesses_.contains(*info.processName)) return false;
  if (strictFiltering_ && !info.canMinimize) return false;
  if (showOnlyVisible_ && info.isCloaked) return false;
  if (monitorExclusive_ && monitor_ != 0) {
    // An unknown (transient) monitor keeps existing buttons but does not add new ones.
    if (info.monitor == 0) return shownNow(w.hwnd);
    if (info.monitor != monitor_) return false;
  }
  return true;
}

// The key that puts windows on one button; empty: a button of its own.
QString TaskbarModel::groupKey(const TaskbarWindow& w) const {
  const QString exe = w.info.processPath.isEmpty()
                          ? QString()
                          : QStringLiteral("exe:") + QDir::cleanPath(w.info.processPath).toLower();
  if (groupBy_ == QLatin1String("process") && !exe.isEmpty()) return exe;
  if (!w.uniqueId) return groupBy_ == QLatin1String("id") ? QString() : exe;
  if (groupBy_ != QLatin1String("id") && w.uniqueId->startsWith(QLatin1String("explorer:")))
    return QStringLiteral("explorer");
  return *w.uniqueId;
}

// The same key for a pinned app, from its pin id alone.
QString TaskbarModel::pinGroupKey(const QString& uniqueId) const {
  if (groupBy_ == QLatin1String("id")) return uniqueId;
  const bool explorer = uniqueId.startsWith(QLatin1String("explorer:"));
  if (groupBy_ == QLatin1String("app")) return explorer ? QStringLiteral("explorer") : uniqueId;
  if (explorer) {
    const QString windows = qEnvironmentVariable("SystemRoot", QStringLiteral("C:\\Windows"));
    return QStringLiteral("exe:") +
           QDir::cleanPath(windows + QStringLiteral("\\explorer.exe")).toLower();
  }
  if (uniqueId.startsWith(QLatin1String("path:")))
    return QStringLiteral("exe:") + QDir::cleanPath(uniqueId.mid(5)).toLower();
  return uniqueId;
}

std::vector<TaskbarModel::Row> TaskbarModel::compute() {
  std::vector<Row> result;
  if (!service_) return result;
  auto& pins = service_->pinStore();

  // The running buttons in order of arrival.
  std::vector<Row> running;
  std::map<QString, size_t> groups;
  for (const TaskbarWindow& w : service_->windows()) {
    if (!visibleHere(w)) continue;
    const QString key = grouping_ ? groupKey(w) : QString();
    const bool grouped = !key.isEmpty();
    if (grouped) {
      const auto group = groups.find(key);
      if (group != groups.end()) {
        running[group->second].members.push_back(w.hwnd);
        running[group->second].memberIds.push_back(w.uniqueId.value_or(QString()));
        continue;
      }
      groups[key] = running.size();
    }
    Row row;
    row.key = grouped ? QStringLiteral("g:") + key : QStringLiteral("w:%1").arg(w.hwnd);
    row.group = key;
    row.uniqueId = w.uniqueId.value_or(QString());
    row.members = {w.hwnd};
    row.memberIds = {row.uniqueId};
    row.running = true;
    running.push_back(std::move(row));
  }

  for (Row& row : running) {
    const TaskbarWindow* rep = nullptr;
    bool allMinimized = true;
    for (WindowHandle hwnd : row.members) {
      const TaskbarWindow* w = service_->window(hwnd);
      if (!w) continue;
      if (!rep || (w->info.isActive && !rep->info.isActive)) rep = w;
      row.active = row.active || w->info.isActive;
      row.flashing = row.flashing || w->info.isFlashing;
      allMinimized = allMinimized && w->minimized;
      const auto& progress = w->info.progress;
      const int priority = progressPriority(progress.state);
      const int current = progressPriority(row.progress.state);
      if (priority < current || (priority == current && progress.value < row.progress.value))
        row.progress = progress;
    }
    row.flashing = row.flashing && !row.active;
    row.minimized = allMinimized && !row.active;
    row.count = static_cast<int>(row.members.size());
    row.iconKey = rep ? rep->hwnd : row.members.front();
    // File Explorer windows on one button show File Explorer's icon, as on the Windows taskbar,
    // not that of the folder in front (Downloads, Pictures).
    if (row.group == QLatin1String("explorer")) {
      const QString windows = qEnvironmentVariable("SystemRoot", QStringLiteral("C:\\Windows"));
      row.iconKey =
          service_->pseudoFor(QStringLiteral("path:") + windows + QStringLiteral("\\explorer.exe"));
    }
    row.title = rep ? rep->info.title : QString();
    row.exe = rep && rep->info.processName ? *rep->info.processName : QString();
    row.className = rep ? rep->info.className : QString();
    row.hwnd = rep ? rep->hwnd : 0;
    row.monitor = rep ? rep->info.monitor : 0;
    row.tooltip =
        row.count > 1 ? QStringLiteral("%1 (%2 windows)").arg(row.title).arg(row.count) : row.title;
    row.pinned = false;
    for (const QString& id : row.memberIds) {
      if (id.isEmpty() || !pins.contains(id)) continue;
      row.pinned = true;
      row.uniqueId = id;
      break;
    }
  }

  // Pinned apps first, in the file's order; the first running button of an app takes its place.
  std::vector<bool> used(running.size(), false);
  for (const QString& id : pins.order()) {
    if (id.startsWith(QLatin1String("divider:"))) {
      Row row;
      row.key = QStringLiteral("d:") + id;
      row.uniqueId = id;
      row.divider = true;
      row.pinned = true;
      result.push_back(std::move(row));
      continue;
    }
    bool placed = false;
    for (size_t i = 0; i < running.size(); ++i) {
      if (used[i]) continue;
      const Row& candidate = running[i];
      const bool mine =
          candidate.uniqueId == id ||
          std::find(candidate.memberIds.begin(), candidate.memberIds.end(), id) !=
              candidate.memberIds.end() ||
          (!candidate.group.isEmpty() && candidate.group == pinGroupKey(id));
      if (!mine) continue;
      used[i] = true;
      result.push_back(running[i]);
      result.back().pinned = true;
      result.back().uniqueId = id;
      placed = true;
      break;
    }
    if (placed) continue;
    Row row;
    row.key = QStringLiteral("p:") + id;
    row.uniqueId = id;
    row.iconKey = service_->pseudoFor(id);
    row.title = pins.title(id).isEmpty() ? id : pins.title(id);
    row.tooltip = row.title;
    row.pinned = true;
    result.push_back(std::move(row));
  }
  for (size_t i = 0; i < running.size(); ++i) {
    if (!used[i]) result.push_back(running[i]);
  }

  for (Row& row : result) {
    if (row.divider) continue;
    service_->iconImage(row.iconKey);  // starts the load; the revision follows it
    row.iconUrl = QStringLiteral("image://windowicon/%1/%2")
                      .arg(row.iconKey)
                      .arg(service_->iconRevision(row.iconKey));
  }
  return result;
}

void TaskbarModel::rebuild() {
  if (rebuilding_) return;
  rebuilding_ = true;
  try {
    apply(compute());
  } catch (const std::exception& error) {
    qWarning().noquote() << "Taskbar: rebuild failed:" << error.what();
  } catch (...) {
    qWarning() << "Taskbar: rebuild failed";
  }
  rebuilding_ = false;
}

void TaskbarModel::apply(std::vector<Row> rows) {
  const int before = rowCount();
  std::set<QString> keep;
  for (const Row& row : rows) keep.insert(row.key);

  const auto updateRow = [this](int at, Row next) {
    Row& current = rows_[static_cast<size_t>(at)];
    if (current == next) return;
    Row withoutProgress = next;
    withoutProgress.progress = current.progress;
    const QList<int> roles =
        withoutProgress == current ? QList<int>{ProgressStateRole, ProgressRole} : QList<int>{};
    current = std::move(next);
    emit dataChanged(index(at), index(at), roles);
  };

  for (int i = static_cast<int>(rows_.size()) - 1; i >= 0; --i) {
    if (keep.count(rows_[static_cast<size_t>(i)].key)) continue;
    beginRemoveRows({}, i, i);
    rows_.erase(rows_.begin() + i);
    endRemoveRows();
  }
  for (size_t i = 0; i < rows.size(); ++i) {
    const int at = static_cast<int>(i);
    if (i < rows_.size() && rows_[i].key == rows[i].key) {
      updateRow(at, std::move(rows[i]));
      continue;
    }
    size_t from = i + 1;
    while (from < rows_.size() && rows_[from].key != rows[i].key) ++from;
    if (from < rows_.size()) {
      beginMoveRows({}, static_cast<int>(from), static_cast<int>(from), {}, at);
      Row moved = std::move(rows_[from]);
      rows_.erase(rows_.begin() + static_cast<long>(from));
      rows_.insert(rows_.begin() + at, std::move(moved));
      endMoveRows();
      updateRow(at, std::move(rows[i]));
    } else {
      beginInsertRows({}, at, at);
      rows_.insert(rows_.begin() + at, std::move(rows[i]));
      endInsertRows();
    }
  }
  if (rowCount() != before) emit countChanged();
}

// --- actions

const TaskbarModel::Row* TaskbarModel::rowAt(int row) const {
  if (row < 0 || row >= static_cast<int>(rows_.size())) return nullptr;
  return &rows_[static_cast<size_t>(row)];
}

void TaskbarModel::activate(int row) {
  const Row* r = rowAt(row);
  if (!r || !service_ || r->divider) return;
  if (!r->running) {
    service_->launchPinned(r->uniqueId);
  } else if (r->members.size() > 1) {
    service_->cycle(r->members);
  } else {
    service_->activate(r->members.front());
  }
}

void TaskbarModel::middleClick(int row) {
  const Row* r = rowAt(row);
  if (!r || !service_ || r->divider) return;
  if (r->running)
    service_->closeWindow(r->members.front());
  else
    service_->launchPinned(r->uniqueId);
}

void TaskbarModel::closeWindow(int row) {
  const Row* r = rowAt(row);
  if (r && service_ && r->running) service_->closeWindow(r->members.front());
}

void TaskbarModel::closeAll(int row) {
  const Row* r = rowAt(row);
  if (!r || !service_ || !r->running) return;
  const std::vector<WindowHandle> members = r->members;  // closing changes the rows
  for (WindowHandle hwnd : members) service_->closeWindow(hwnd);
}

void TaskbarModel::togglePin(int row) {
  const Row* r = rowAt(row);
  if (!r || !service_) return;
  if (r->pinned)
    service_->unpinApp(r->uniqueId);
  else if (r->running)
    service_->pinWindow(r->members.front());
}

QVariantList TaskbarModel::windows(int row) {
  QVariantList result;
  const Row* r = rowAt(row);
  if (!r || !service_ || !r->running) return result;
  for (WindowHandle hwnd : r->members) {
    const TaskbarWindow* w = service_->window(hwnd);
    if (!w) continue;
    service_->iconImage(hwnd);  // starts the load; the revision follows it
    result.append(QVariantMap{
        {QStringLiteral("hwnd"), static_cast<qlonglong>(hwnd)},
        {QStringLiteral("title"), w->info.title},
        {QStringLiteral("active"), w->info.isActive},
        {QStringLiteral("minimized"), w->minimized},
        {QStringLiteral("iconUrl"), QStringLiteral("image://windowicon/%1/%2")
                                        .arg(hwnd)
                                        .arg(service_->iconRevision(hwnd))},
    });
  }
  return result;
}

void TaskbarModel::activateWindow(qlonglong hwnd) {
  const auto handle = static_cast<WindowHandle>(hwnd);
  if (service_ && handle != 0 && shownNow(handle)) service_->activate(handle);
}

void TaskbarModel::closeWindowHandle(qlonglong hwnd) {
  const auto handle = static_cast<WindowHandle>(hwnd);
  if (service_ && handle != 0 && shownNow(handle)) service_->closeWindow(handle);
}

void TaskbarModel::raise(int row) {
  const Row* r = rowAt(row);
  if (!r || !service_ || r->members.empty()) return;
  WindowHandle target = r->members.front();
  for (WindowHandle hwnd : r->members) {
    const TaskbarWindow* w = service_->window(hwnd);
    if (w && w->info.isActive) target = hwnd;
  }
  service_->raise(target);
}

void TaskbarModel::raiseWindow(qlonglong hwnd) {
  const auto handle = static_cast<WindowHandle>(hwnd);
  if (service_ && handle != 0 && shownNow(handle)) service_->raise(handle);
}

QPointF TaskbarModel::cursorPos() const { return QCursor::pos(); }

void TaskbarModel::launchNew(int row) {
  const Row* r = rowAt(row);
  if (r && service_) service_->launchApp(r->uniqueId, r->members.empty() ? 0 : r->members.front());
}

void TaskbarModel::openFiles(int row, const QStringList& urls) {
  const Row* r = rowAt(row);
  if (!r || !service_) return;
  QStringList files;
  for (const QString& text : urls) {
    const QUrl url(text);
    const QString path = url.isLocalFile() ? url.toLocalFile() : text;
    if (!path.isEmpty() && !path.contains(QLatin1String("://"))) files << path;
  }
  if (!files.isEmpty())
    service_->launchApp(r->uniqueId, r->members.empty() ? 0 : r->members.front(), files);
}

QVariantList TaskbarModel::recent(int row, int max) {
  QVariantList result;
  const Row* r = rowAt(row);
  if (!r || !service_) return result;
  for (const RecentItem& item : service_->recentItems(r->uniqueId, max)) {
    result.append(
        QVariantMap{{QStringLiteral("title"), item.title}, {QStringLiteral("path"), item.path}});
  }
  return result;
}

QVariantList TaskbarModel::jumpList(int row, int maxRecent) {
  QVariantList sections;
  jumpItems_.clear();
  const Row* r = rowAt(row);
  if (!r || !service_) return sections;
  const JumpList list =
      service_->cachedJumpList(r->uniqueId, r->members.empty() ? 0 : r->members.front(), maxRecent)
          .list;
  for (const JumpSection& section : list.sections) {
    QVariantList items;
    for (const JumpItem& item : section.items) {
      items.append(QVariantMap{{QStringLiteral("title"), item.title},
                               {QStringLiteral("key"), static_cast<int>(jumpItems_.size())},
                               {QStringLiteral("document"), item.document},
                               {QStringLiteral("separator"), item.separator}});
      jumpItems_.push_back(item);
    }
    if (!items.isEmpty()) {
      sections.append(
          QVariantMap{{QStringLiteral("title"), section.title}, {QStringLiteral("items"), items}});
    }
  }
  return sections;
}

QString TaskbarModel::appName(int row) const {
  const Row* r = rowAt(row);
  if (!r || !service_) return {};
  // As last read with the jump list (finding the shortcut takes a while): the window title until.
  const QString name =
      service_->cachedJumpList(r->uniqueId, r->members.empty() ? 0 : r->members.front(), 8).appName;
  return name.isEmpty() ? r->title : name;
}

void TaskbarModel::prefetchJumpList(int row) {
  const Row* r = rowAt(row);
  if (r && service_)
    service_->refreshJumpList(r->uniqueId, r->members.empty() ? 0 : r->members.front(), 8);
}

void TaskbarModel::runJumpItem(int row, int key) {
  const Row* r = rowAt(row);
  if (!r || !service_ || key < 0 || key >= static_cast<int>(jumpItems_.size())) return;
  service_->runJumpItem(r->uniqueId, r->members.empty() ? 0 : r->members.front(),
                        jumpItems_[static_cast<size_t>(key)]);
}

void TaskbarModel::addDivider(int row) {
  const Row* r = rowAt(row);
  if (!r || !service_) return;
  if (!r->pinned && r->running) service_->pinWindow(r->members.front());
  service_->addDivider(r->uniqueId);
}

void TaskbarModel::moveTo(int from, int to) {
  const Row* r = rowAt(from);
  if (!r || !service_ || from == to || from + 1 == to) return;
  const QString id = r->uniqueId;
  if (id.isEmpty()) return;
  QString before;
  for (int i = std::max(0, to); i < rowCount(); ++i) {
    const Row* target = rowAt(i);
    if (!target || !target->pinned) break;
    if (target->uniqueId != id) {
      before = target->uniqueId;
      break;
    }
  }
  if (!r->pinned) {
    if (!r->running || r->members.empty()) return;
    service_->pinWindow(r->members.front());
  }
  service_->movePin(id, before);
}

void TaskbarModel::removeDivider(int row) {
  const Row* r = rowAt(row);
  if (r && service_ && r->divider) service_->unpinApp(r->uniqueId);
}

void TaskbarModel::launch(int row) {
  const Row* r = rowAt(row);
  if (r && service_ && !r->uniqueId.isEmpty() && r->pinned) service_->launchPinned(r->uniqueId);
}

}  // namespace waku::taskbar
