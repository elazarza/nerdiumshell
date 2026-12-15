#pragma once

#include <QtQml/qqmlregistration.h>

#include <QAbstractListModel>
#include <QPointF>
#include <QPointer>
#include <QString>
#include <QStringList>
#include <QVariantList>
#include <QWindow>
#include <vector>

#include "features/taskbar/qml/taskbar_service.h"

namespace waku::taskbar {

// The buttons of one Taskbar widget: the service's windows filtered for this widget (monitor,
// strict, hidden, ignore lists) and grouped per app, after the pinned apps. Recomputed from the
// service on every change and applied as removals, insertions, moves and dataChanged, so open
// menus and delegates survive. GUI thread only; no thread of its own.
//
// Order: pinned apps in pin-file order (a pinned app whose windows are all filtered out, or that
// does not run, is a button of its own that launches it), then the other buttons by the arrival
// of their first window.
class TaskbarModel : public QAbstractListModel {
  Q_OBJECT
  QML_ELEMENT
  Q_PROPERTY(waku::taskbar::TaskbarService* service READ service WRITE setService NOTIFY
                 serviceChanged FINAL)
  Q_PROPERTY(QWindow* window READ window WRITE setWindow NOTIFY windowChanged FINAL)
  Q_PROPERTY(bool grouping READ grouping WRITE setGrouping NOTIFY filterChanged FINAL)
  // What makes windows one button when `grouping` is on: "id" (the default) the app id of each
  // window, so every File Explorer folder is its own button; "app" the same, but all File Explorer
  // windows together; "process" the program file, so every window of one .exe shares a button.
  Q_PROPERTY(QString groupBy READ groupBy WRITE setGroupBy NOTIFY filterChanged FINAL)
  Q_PROPERTY(
      bool showOnlyVisible READ showOnlyVisible WRITE setShowOnlyVisible NOTIFY filterChanged FINAL)
  Q_PROPERTY(
      bool strictFiltering READ strictFiltering WRITE setStrictFiltering NOTIFY filterChanged FINAL)
  Q_PROPERTY(bool monitorExclusive READ monitorExclusive WRITE setMonitorExclusive NOTIFY
                 filterChanged FINAL)
  Q_PROPERTY(
      QStringList ignoreTitles READ ignoreTitles WRITE setIgnoreTitles NOTIFY filterChanged FINAL)
  Q_PROPERTY(QStringList ignoreClasses READ ignoreClasses WRITE setIgnoreClasses NOTIFY
                 filterChanged FINAL)
  Q_PROPERTY(QStringList ignoreProcesses READ ignoreProcesses WRITE setIgnoreProcesses NOTIFY
                 filterChanged FINAL)
  Q_PROPERTY(int count READ rowCount NOTIFY countChanged FINAL)

 public:
  enum Role {
    KeyRole = Qt::UserRole + 1,
    TitleRole,
    TooltipRole,
    IconUrlRole,  // image://windowicon/<key>/<revision>
    CountRole,    // windows behind the button
    PinnedRole,
    RunningRole,
    ActiveRole,
    MinimizedRole,
    FlashingRole,
    UniqueIdRole,
    ExeRole,            // process name of the (first) window, "foo.exe"
    ClassNameRole,      // window class of it
    HwndRole,           // its handle, as a number
    MonitorHandleRole,  // the HMONITOR it is on, 0 when unknown (matches Workspaces monitors)
    ProgressStateRole,  // "none", "indeterminate", "normal", "error", "paused"
    ProgressRole,       // 0..1
    DividerRole,        // a divider between pinned apps (a "divider:<id>" pin), not an app
  };

  explicit TaskbarModel(QObject* parent = nullptr);

  int rowCount(const QModelIndex& parent = {}) const override;
  QVariant data(const QModelIndex& index, int role) const override;
  QHash<int, QByteArray> roleNames() const override;

  TaskbarService* service() const { return service_; }
  void setService(TaskbarService* service);
  QWindow* window() const { return window_; }
  // The bar window: starts the service's tracker on it and, with monitorExclusive, says which
  // monitor this widget is on (following the window when it moves).
  void setWindow(QWindow* window);
  bool grouping() const { return grouping_; }
  void setGrouping(bool value);
  QString groupBy() const { return groupBy_; }
  void setGroupBy(const QString& value);
  bool showOnlyVisible() const { return showOnlyVisible_; }
  void setShowOnlyVisible(bool value);
  bool strictFiltering() const { return strictFiltering_; }
  void setStrictFiltering(bool value);
  bool monitorExclusive() const { return monitorExclusive_; }
  void setMonitorExclusive(bool value);
  QStringList ignoreTitles() const { return ignoreTitles_; }
  void setIgnoreTitles(const QStringList& value);
  QStringList ignoreClasses() const { return ignoreClasses_; }
  void setIgnoreClasses(const QStringList& value);
  QStringList ignoreProcesses() const { return ignoreProcesses_; }
  void setIgnoreProcesses(const QStringList& value);

  // Left click: focus, minimise or restore the window; cycle through a group; launch a pinned
  // app that does not run.
  Q_INVOKABLE void activate(int row);
  // Middle click: close the window (the first of a group); launch a pinned app that does not run.
  Q_INVOKABLE void middleClick(int row);
  Q_INVOKABLE void closeWindow(int row);
  Q_INVOKABLE void closeAll(int row);
  // Pins the app of the button, or unpins it.
  Q_INVOKABLE void togglePin(int row);
  // Starts the pinned app of the button.
  Q_INVOKABLE void launch(int row);
  // Dividers group the pinned apps, as on the macOS dock: one goes in after the button (a button
  // that is not pinned is pinned first, so the divider has a place), and a divider is removed.
  Q_INVOKABLE void addDivider(int row);
  // Drag to rearrange: the button of `from` goes right before the button now at `to` (rowCount()
  // for after the last pinned one). A running app that is not pinned is pinned there; the pinned
  // apps and dividers come first, so a place among the unpinned ones means the end of the pins.
  Q_INVOKABLE void moveTo(int from, int to);
  Q_INVOKABLE void removeDivider(int row);
  // Brings the window of the button up (the active one of a group, else its first) without ever
  // minimising it: a file dragged and held over the button.
  Q_INVOKABLE void raise(int row);
  // The same for one window of a button, by handle (a drag held over its preview).
  Q_INVOKABLE void raiseWindow(qlonglong hwnd);
  // The mouse cursor, in global logical coordinates (as a window's x and y).
  Q_INVOKABLE QPointF cursorPos() const;
  // Starts the app of the button again (a new window), running or pinned.
  Q_INVOKABLE void launchNew(int row);
  // Opens files (file: URLs or paths, as a drop gives them) with the app of the button.
  Q_INVOKABLE void openFiles(int row, const QStringList& urls);
  // The documents in the app's jump list, recent first: [{ title, path }].
  Q_INVOKABLE QVariantList recent(int row, int max = 8);
  // The app's jump list, as the Windows taskbar's right-click menu shows it: [{ title, items:
  // [{ title, key, document, separator }] }] (pinned files, its categories, recent files, its
  // tasks), as last read; a fresh read runs in the background and jumpListChanged(row) tells when
  // it is in. runJumpItem(row, key) opens an item of the list last returned.
  Q_INVOKABLE QVariantList jumpList(int row, int maxRecent = 8);
  // The app's name for the menu (its shortcut's, as the Windows taskbar shows it).
  Q_INVOKABLE QString appName(int row) const;
  // Starts reading the app's jump list in the background, so its menu opens filled (hover).
  Q_INVOKABLE void prefetchJumpList(int row);
  Q_INVOKABLE void runJumpItem(int row, int key);
  // The windows behind a button, for a window picker: [{ hwnd, title, active, minimized,
  // iconUrl }], in the order they appeared. Empty for a pinned app that does not run. Starts
  // loading the icons it does not have yet; ask again for the loaded ones.
  Q_INVOKABLE QVariantList windows(int row);
  // One window of a button, by handle: focus it (restore it when minimised, minimise it when it is
  // already in front), or close it. Handles that are not on this taskbar are ignored.
  Q_INVOKABLE void activateWindow(qlonglong hwnd);
  Q_INVOKABLE void closeWindowHandle(qlonglong hwnd);

 signals:
  void serviceChanged();
  void windowChanged();
  void filterChanged();
  void countChanged();
  // A fresh jump list of the app of `row` is in: ask jumpList(row) again.
  void jumpListChanged(int row);

 private:
  std::vector<JumpItem> jumpItems_;  // the items of the last jumpList(), by key

  struct Row {
    QString key;
    QString uniqueId;
    std::vector<WindowHandle> members;  // empty for a pinned app that does not run
    QString group;                       // the grouping key; empty when not grouped
    std::vector<QString> memberIds;      // the app ids of the members
    WindowHandle iconKey = 0;
    QString title;
    QString tooltip;
    QString iconUrl;
    int count = 0;
    bool pinned = false;
    bool running = false;
    bool active = false;
    bool minimized = false;
    bool flashing = false;
    bool divider = false;
    QString exe;
    QString className;
    WindowHandle hwnd = 0;
    WindowHandle monitor = 0;
    WindowProgress progress;

    bool operator==(const Row&) const = default;
  };

  void rebuild();
  std::vector<Row> compute();
  bool visibleHere(const TaskbarWindow& w) const;
  QString groupKey(const TaskbarWindow& w) const;
  QString pinGroupKey(const QString& uniqueId) const;
  bool shownNow(WindowHandle hwnd) const;
  void apply(std::vector<Row> rows);
  void updateMonitor();
  const Row* rowAt(int row) const;

  QPointer<TaskbarService> service_;
  QPointer<QWindow> window_;
  bool grouping_ = false;
  QString groupBy_ = QStringLiteral("id");
  bool showOnlyVisible_ = false;
  bool strictFiltering_ = true;
  bool monitorExclusive_ = false;
  QStringList ignoreTitles_;
  QStringList ignoreClasses_;
  QStringList ignoreProcesses_;
  WindowHandle monitor_ = 0;
  std::vector<Row> rows_;
  bool rebuilding_ = false;
};

}  // namespace waku::taskbar
