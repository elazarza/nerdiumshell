#include <windows.h>
#include <gtest/gtest.h>

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QImage>
#include <QJsonObject>
#include <QPixmap>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>
#include <QTimer>
#include <QtEndian>
#include <atomic>
#include <cstdio>
#include <map>

#include "features/taskbar/app_identity.h"
#include "features/taskbar/jump_list.h"
#include "features/taskbar/package_logo.h"
#include "features/taskbar/pin_store.h"
#include "features/taskbar/pin_support.h"
#include "features/taskbar/taskbar_icons.h"
#include "features/taskbar/testing/fake_window_system.h"
#include "features/taskbar/window_system.h"
#include "features/taskbar/window_tracker.h"

using namespace waku::taskbar;

namespace {

constexpr const char* kRecycleBinId = "explorer:::{645FF040-5081-101B-9F08-00AA002F954E}";

constexpr WindowHandle kFirst = 101;
constexpr WindowHandle kSecond = 102;
constexpr WindowHandle kThird = 103;

}  // namespace

// --- window tracker

TEST(TaskbarProgressNative, ReceivesValidatedProgressFromAnyThreadAndStopsCleanly) {
  struct Owner {
    HWND hwnd = CreateWindowExW(0, L"STATIC", L"", WS_POPUP, 0, 0, 1, 1, nullptr, nullptr,
                                GetModuleHandleW(nullptr), nullptr);
    ~Owner() {
      if (hwnd) DestroyWindow(hwnd);
    }
  } owner;
  ASSERT_NE(owner.hwnd, nullptr);
  const auto handle = reinterpret_cast<WindowHandle>(owner.hwnd);
  const auto pid = static_cast<std::uint32_t>(GetCurrentProcessId());
  auto cache = std::make_shared<ProgressCache>();
  auto receiver = makeWin32ProgressReceiver(cache);
  ASSERT_NE(receiver, nullptr);
  HWND window = nullptr;
  while ((window = FindWindowExW(nullptr, window, L"WakuTaskbarProgress", nullptr))) {
    DWORD process = 0;
    GetWindowThreadProcessId(window, &process);
    if (process == GetCurrentProcessId()) break;
  }
  ASSERT_NE(window, nullptr);
  // The receiver runs its own thread: a send returns after it was handled there.
  SendMessageW(window, WM_USER + 65, handle, 1);
  EXPECT_EQ(cache->get(handle, pid)->state, ProgressState::Indeterminate);
  SendMessageW(window, WM_USER + 64, handle, 32767);
  EXPECT_EQ(cache->get(handle, pid)->state, ProgressState::Normal);
  EXPECT_DOUBLE_EQ(cache->get(handle, pid)->value, 0.5);
  SendMessageW(window, WM_USER + 64, handle, -1);
  SendMessageW(window, WM_USER + 64, handle, 65535);
  SendMessageW(window, WM_USER + 65, handle, 3);
  // Not a window: nothing is kept for it.
  SendMessageW(window, WM_USER + 65, 0x7ffffff0, 1);
  EXPECT_DOUBLE_EQ(cache->get(handle, pid)->value, 0.5);
  EXPECT_EQ(cache->get(handle, pid)->state, ProgressState::Normal);
  EXPECT_EQ(cache->size(), 1u);
  SendMessageW(window, WM_USER + 64, handle, 65534);
  EXPECT_DOUBLE_EQ(cache->get(handle, pid)->value, 1);
  receiver.reset();
  EXPECT_FALSE(IsWindow(window));
}

class TrackerTest : public testing::Test {
 protected:
  void SetUp() override {
    system_ = std::make_shared<FakeSystem>(QStringLiteral("explorer.exe"));
    tracker_ = std::make_unique<WindowTracker>(system_);
    QObject::connect(
        tracker_.get(), &WindowTracker::windowAdded,
        [this](WindowHandle h, const WindowInfo&) { events << QStringLiteral("add %1").arg(h); });
    QObject::connect(tracker_.get(), &WindowTracker::windowRemoved,
                     [this](WindowHandle h, const WindowInfo&) {
                       events << QStringLiteral("remove %1").arg(h);
                     });
    QObject::connect(tracker_.get(), &WindowTracker::windowUpdated,
                     [this](WindowHandle h, const WindowInfo&) {
                       events << QStringLiteral("update %1").arg(h);
                     });
    QObject::connect(tracker_.get(), &WindowTracker::windowMinimizeChanged,
                     [this](WindowHandle h, bool m) {
                       events << QStringLiteral("minimize %1 %2").arg(h).arg(m);
                     });
  }

  // The handlers queued with a zero delay (show, hide, minimize) run on the next pass.
  static void runQueued() {
    QCoreApplication::sendPostedEvents();
    QCoreApplication::processEvents();
  }
  // Waits for the first event of a delayed handler (the 50 ms cloak, the 100 ms uncloak, the
  // 50 ms redraw debounce), then lets anything queued behind it run, so an exact comparison also
  // sees a second event that should not be there.
  bool waitForEvents() {
    const bool any = QTest::qWaitFor([&] { return !events.isEmpty(); }, 5000);
    runQueued();
    return any;
  }
  // No debounced update is left that could still report.
  bool noPendingUpdate() const {
    for (const QTimer* timer : tracker_->findChildren<QTimer*>()) {
      if (timer->isActive()) return false;
    }
    return true;
  }

  std::shared_ptr<FakeSystem> system_;
  std::unique_ptr<WindowTracker> tracker_;
  QStringList events;
};

TEST_F(TrackerTest, StartEnumeratesTaskbarWindowsOnly) {
  system_->add(kFirst);
  system_->add(kSecond).taskbar = false;
  system_->foreground = kFirst;
  EXPECT_FALSE(tracker_->start(0));
  ASSERT_TRUE(tracker_->start(1));
  EXPECT_EQ(events, (QStringList{"add 101", "update 101"}));
  EXPECT_TRUE(tracker_->isActive(kFirst));
  EXPECT_FALSE(tracker_->isTracked(kSecond));
}

TEST_F(TrackerTest, ShellHookCreateDestroyAndActivate) {
  ASSERT_TRUE(tracker_->start(1));
  system_->add(kFirst);
  system_->add(kSecond);
  tracker_->handleShellHook(shell::kWindowCreated, kFirst);
  tracker_->handleShellHook(shell::kWindowCreated, kSecond);
  EXPECT_EQ(events, (QStringList{"add 101", "add 102"}));

  events.clear();
  tracker_->handleShellHook(shell::kWindowActivated, kFirst);
  EXPECT_EQ(events, (QStringList{"update 101"}));
  events.clear();
  tracker_->handleShellHook(shell::kWindowActivated, kSecond);
  EXPECT_EQ(events.size(), 2);
  EXPECT_FALSE(tracker_->isActive(kFirst));
  EXPECT_TRUE(tracker_->isActive(kSecond));

  events.clear();
  tracker_->handleShellHook(shell::kWindowDestroyed, kFirst);
  EXPECT_EQ(events, (QStringList{"remove 101"}));
  EXPECT_FALSE(tracker_->isTracked(kFirst));
}

TEST_F(TrackerTest, ActivatingAnUnknownWindowAddsItActive) {
  ASSERT_TRUE(tracker_->start(1));
  system_->add(kFirst);
  tracker_->handleShellHook(shell::kRudeAppActivated, kFirst);
  EXPECT_TRUE(tracker_->isActive(kFirst));
  EXPECT_EQ(events, (QStringList{"add 101"}));
}

// SQL Server Management Studio: the main window shows before it has a title (so it does not
// qualify yet), its Connect dialog takes the focus at once, and the title comes after. The name
// change and the dialog's activation each bring the main window in.
TEST_F(TrackerTest, AWindowThatGetsItsTitleAfterShowingIsAdded) {
  system_->add(kFirst, QString());
  ASSERT_TRUE(tracker_->start(1));
  tracker_->handleWinEvent(shell::kEventObjectShow, kFirst, 0, 0);
  runQueued();
  EXPECT_FALSE(tracker_->isTracked(kFirst));
  system_->rows[kFirst].info.title = QStringLiteral("Microsoft SQL Server Management Studio");
  tracker_->handleWinEvent(shell::kEventObjectNameChange, kFirst, 0, 0);
  runQueued();
  EXPECT_TRUE(tracker_->isTracked(kFirst));
  EXPECT_EQ(events, (QStringList{"add 101"}));
}

TEST_F(TrackerTest, ANameChangeOfATrackedOrNonCandidateWindowCostsNothing) {
  system_->add(kFirst);
  system_->add(kSecond).candidate = false;
  ASSERT_TRUE(tracker_->start(1));
  events.clear();
  system_->queries = 0;
  // A tracked window's title follows the shell's redraw (debounced), not every name change.
  tracker_->handleWinEvent(shell::kEventObjectNameChange, kFirst, 0, 0);
  tracker_->handleWinEvent(shell::kEventObjectNameChange, kSecond, 0, 0);
  tracker_->handleWinEvent(shell::kEventObjectNameChange, kFirst, 4, 0);  // a child object
  runQueued();
  EXPECT_TRUE(events.isEmpty());
  EXPECT_EQ(system_->queries, 0);
}

TEST_F(TrackerTest, ActivatingAnOwnedDialogAddsItsOwnerActive) {
  ASSERT_TRUE(tracker_->start(1));
  system_->add(kFirst, QStringLiteral("Microsoft SQL Server Management Studio"));
  FakeSystem::Row& dialog = system_->add(kSecond, QStringLiteral("Connect to Server"));
  dialog.taskbar = false;  // owned: no button of its own
  dialog.owner = kFirst;
  tracker_->handleShellHook(shell::kWindowActivated, kSecond);
  EXPECT_TRUE(tracker_->isTracked(kFirst));
  EXPECT_TRUE(tracker_->isActive(kFirst));
  EXPECT_FALSE(tracker_->isTracked(kSecond));
  EXPECT_EQ(events, (QStringList{"add 101"}));
}

TEST_F(TrackerTest, ActivatingAnOwnedDialogMarksItsTrackedOwnerActive) {
  system_->add(kFirst);
  system_->add(kSecond);
  ASSERT_TRUE(tracker_->start(1));
  tracker_->handleShellHook(shell::kWindowActivated, kSecond);
  FakeSystem::Row& dialog = system_->add(kThird, QStringLiteral("Save As"));
  dialog.taskbar = false;
  dialog.owner = kFirst;
  events.clear();
  tracker_->handleShellHook(shell::kWindowActivated, kThird);
  EXPECT_TRUE(tracker_->isActive(kFirst));
  EXPECT_FALSE(tracker_->isActive(kSecond));
  EXPECT_EQ(events.size(), 2);  // kSecond off, kFirst on
}

TEST_F(TrackerTest, FlashSetsTheFlagOnceAndActivationClearsIt) {
  system_->add(kFirst);
  ASSERT_TRUE(tracker_->start(1));
  events.clear();
  tracker_->handleShellHook(shell::kFlash, kFirst);
  EXPECT_TRUE(tracker_->isFlashing(kFirst));
  EXPECT_EQ(events, (QStringList{"update 101"}));
  events.clear();
  tracker_->handleShellHook(shell::kFlash, kFirst);  // unchanged: nothing to report
  EXPECT_TRUE(events.isEmpty());
  tracker_->handleShellHook(shell::kWindowActivated, kFirst);
  EXPECT_FALSE(tracker_->isFlashing(kFirst));
}

TEST_F(TrackerTest, RedrawIsDebouncedAndReportsTitleChanges) {
  system_->add(kFirst, QStringLiteral("Before"));
  ASSERT_TRUE(tracker_->start(1));
  events.clear();
  system_->rows[kFirst].info.title = QStringLiteral("After");
  tracker_->handleShellHook(shell::kRedraw, kFirst);
  tracker_->handleShellHook(shell::kRedraw, kFirst);
  EXPECT_TRUE(events.isEmpty());
  ASSERT_TRUE(waitForEvents());
  EXPECT_TRUE(noPendingUpdate());
  EXPECT_EQ(events, (QStringList{"update 101"}));
  EXPECT_EQ(tracker_->window(kFirst)->title, QStringLiteral("After"));
}

TEST_F(TrackerTest, CloakedWindowsAreDroppedUnlessKeptOrUwp) {
  system_->add(kFirst);
  system_->add(kSecond).info.className = QStringLiteral("ApplicationFrameWindow");
  ASSERT_TRUE(tracker_->start(1));
  events.clear();
  tracker_->handleWinEvent(shell::kEventObjectCloaked, kFirst, 0, 0);
  tracker_->handleWinEvent(shell::kEventObjectCloaked, kSecond, 0, 0);
  // Both cloak handlers share the 50 ms delay and run in the order they were queued.
  ASSERT_TRUE(QTest::qWaitFor([&] { return events.size() >= 2; }, 5000));
  runQueued();
  EXPECT_FALSE(tracker_->isTracked(kFirst));
  EXPECT_TRUE(tracker_->isTracked(kSecond));
  EXPECT_TRUE(events.contains(QStringLiteral("remove 101")));
  EXPECT_TRUE(events.contains(QStringLiteral("update 102")));

  // Uncloaking brings the dropped window back.
  events.clear();
  tracker_->handleWinEvent(shell::kEventObjectUncloaked, kFirst, 0, 0);
  ASSERT_TRUE(waitForEvents());
  EXPECT_EQ(events, (QStringList{"add 101"}));
}

TEST_F(TrackerTest, KeepCloakedTasksKeepsAndRefreshes) {
  system_->add(kFirst);
  ASSERT_TRUE(tracker_->start(1));
  tracker_->keepCloakedTasks(true);
  tracker_->keepCloakedTasks(false);  // never downgrades
  EXPECT_TRUE(tracker_->keepsCloakedTasks());
  events.clear();
  system_->rows[kFirst].info.isCloaked = true;
  tracker_->handleWinEvent(shell::kEventObjectCloaked, kFirst, 0, 0);
  ASSERT_TRUE(waitForEvents());
  EXPECT_TRUE(tracker_->isTracked(kFirst));
  EXPECT_EQ(events, (QStringList{"update 101"}));
}

TEST_F(TrackerTest, WinEventsFromChildObjectsAreIgnoredAndHideRemoves) {
  system_->add(kFirst);
  ASSERT_TRUE(tracker_->start(1));
  events.clear();
  tracker_->handleWinEvent(shell::kEventObjectHide, kFirst, 1, 0);
  tracker_->handleWinEvent(shell::kEventObjectHide, 0, 0, 0);
  runQueued();
  EXPECT_TRUE(events.isEmpty());
  tracker_->handleWinEvent(shell::kEventObjectHide, kFirst, 0, 0);
  runQueued();
  EXPECT_EQ(events, (QStringList{"remove 101"}));
}

TEST_F(TrackerTest, MinimizeEventsOnlyForTrackedWindows) {
  system_->add(kFirst);
  ASSERT_TRUE(tracker_->start(1));
  events.clear();
  tracker_->handleWinEvent(shell::kEventSystemMinimizeStart, kFirst, 0, 0);
  tracker_->handleWinEvent(shell::kEventSystemMinimizeEnd, kFirst, 0, 0);
  tracker_->handleWinEvent(shell::kEventSystemMinimizeStart, kSecond, 0, 0);
  runQueued();
  EXPECT_EQ(events, (QStringList{"minimize 101 1", "minimize 101 0"}));
}

TEST_F(TrackerTest, WindowThatStopsQualifyingIsRemovedOnUpdate) {
  system_->add(kFirst);
  ASSERT_TRUE(tracker_->start(1));
  events.clear();
  system_->rows[kFirst].taskbar = false;
  tracker_->handleShellHook(shell::kWindowReplacing, kFirst);
  EXPECT_EQ(events, (QStringList{"remove 101"}));
}

// The system-wide show events fire for every tooltip, menu and child control: those never cost
// the full query (process, DWM, title).
TEST_F(TrackerTest, AWindowThatCannotQualifyIsSkippedWithoutAQuery) {
  ASSERT_TRUE(tracker_->start(1));
  for (WindowHandle hwnd = 200; hwnd < 300; ++hwnd) system_->add(hwnd).candidate = false;
  events.clear();
  system_->queries = 0;
  for (WindowHandle hwnd = 200; hwnd < 300; ++hwnd)
    tracker_->handleWinEvent(shell::kEventObjectShow, hwnd, 0, 0);
  runQueued();
  EXPECT_TRUE(events.isEmpty());
  EXPECT_EQ(system_->queries, 0);  // before: one per event
}

TEST_F(TrackerTest, AUwpFrameThatCannotQualifyYetIsTriedAgain) {
  ASSERT_TRUE(tracker_->start(1));
  FakeSystem::Row& row = system_->add(kFirst);
  row.info.className = QStringLiteral("ApplicationFrameWindow");
  row.candidate = false;
  tracker_->handleWinEvent(shell::kEventObjectShow, kFirst, 0, 0);
  runQueued();
  EXPECT_FALSE(tracker_->isTracked(kFirst));
  system_->rows[kFirst].candidate = true;  // it became a visible top-level frame
  EXPECT_TRUE(QTest::qWaitFor([&] { return tracker_->isTracked(kFirst); }, 2000));
}

TEST_F(TrackerTest, AnEventQueriesTheWindowOnce) {
  system_->add(kFirst, QStringLiteral("Before"));
  ASSERT_TRUE(tracker_->start(1));
  events.clear();
  system_->queries = 0;
  system_->rows[kFirst].info.title = QStringLiteral("After");
  tracker_->handleShellHook(shell::kWindowReplacing, kFirst);  // an update
  EXPECT_EQ(system_->queries, 1);                              // before: four
  EXPECT_EQ(events, (QStringList{"update 101"}));
  EXPECT_EQ(tracker_->window(kFirst)->title, QStringLiteral("After"));

  system_->queries = 0;
  system_->add(kSecond);
  tracker_->handleShellHook(shell::kWindowCreated, kSecond);  // an add
  EXPECT_EQ(system_->queries, 1);                             // before: three
  system_->queries = 0;
  tracker_->handleWinEvent(shell::kEventObjectCloaked, kSecond, 0, 0);
  ASSERT_TRUE(QTest::qWaitFor([&] { return !tracker_->isTracked(kSecond); }, 5000));
  runQueued();
  EXPECT_EQ(system_->queries, 2);  // the cloak read and the removal snapshot; before: three
  EXPECT_FALSE(tracker_->isTracked(kSecond));
}

TEST_F(TrackerTest, RedrawsWithinTheDelayShareOneTimer) {
  system_->add(kFirst, QStringLiteral("Before"));
  ASSERT_TRUE(tracker_->start(1));
  events.clear();
  system_->rows[kFirst].info.title = QStringLiteral("After");
  for (int i = 0; i < 20; ++i) tracker_->handleShellHook(shell::kRedraw, kFirst);
  EXPECT_EQ(tracker_->findChildren<QTimer*>().size(), 1);
  EXPECT_TRUE(events.isEmpty());
  ASSERT_TRUE(waitForEvents());
  EXPECT_TRUE(noPendingUpdate());
  EXPECT_EQ(events, (QStringList{"update 101"}));
}

// --- platform helpers

// Windows disables a main window while its modal dialog is open (SQL Server Management Studio's
// Connect dialog, any Save As): it keeps its button. Only minimizing it waits for the dialog.
TEST(TaskbarWindowSystem, AWindowDisabledByItsDialogStillQualifiesAsMinimizable) {
  HWND hwnd = CreateWindowExW(0, L"STATIC", L"Main", WS_OVERLAPPEDWINDOW, 0, 0, 100, 100, nullptr,
                              nullptr, GetModuleHandleW(nullptr), nullptr);
  ASSERT_NE(hwnd, nullptr);
  const auto system = makeWin32WindowSystem();
  const auto handle = reinterpret_cast<WindowHandle>(hwnd);
  EXPECT_TRUE(system->query(handle).canMinimize);
  EnableWindow(hwnd, FALSE);
  EXPECT_TRUE(system->query(handle).canMinimize);
  EXPECT_FALSE(system->canMinimize(handle));
  EnableWindow(hwnd, TRUE);
  SetWindowLongW(hwnd, GWL_STYLE, GetWindowLongW(hwnd, GWL_STYLE) & ~WS_MINIMIZEBOX);
  EXPECT_FALSE(system->query(handle).canMinimize);
  DestroyWindow(hwnd);
}

TEST(TaskbarIdentity, CommandLineArgumentsSplitOffTheProgram) {
  EXPECT_EQ(commandLineArguments(QStringLiteral("\"C:\\Windows\\system32\\mmc.exe\" devmgmt.msc")),
            QStringLiteral("devmgmt.msc"));
  EXPECT_EQ(commandLineArguments(QStringLiteral("rundll32.exe shell32.dll,Control_RunDLL")),
            QStringLiteral("shell32.dll,Control_RunDLL"));
  EXPECT_EQ(commandLineArguments(QStringLiteral("\"C:\\a b\\x.exe\"")), QString());
  EXPECT_EQ(commandLineArguments(QStringLiteral("x.exe")), QString());
}

TEST(TaskbarIdentity, VersionedAppPathsHaveAStableVariant) {
  const auto electron = normalizedTargets(QStringLiteral("C:\\Apps\\Chat\\app-1.2.3\\Chat.exe"));
  ASSERT_EQ(electron.size(), 2u);
  EXPECT_EQ(electron[1], QStringLiteral("c:\\apps\\chat\\chat.exe"));

  const auto scoop =
      normalizedTargets(QStringLiteral("C:\\Users\\u\\scoop\\apps\\tool\\1.2.3.4\\tool.exe"));
  ASSERT_EQ(scoop.size(), 2u);
  EXPECT_EQ(scoop[1], QStringLiteral("c:\\users\\u\\scoop\\apps\\tool\\tool.exe"));

  EXPECT_EQ(normalizedTargets(QStringLiteral("C:\\Tools\\plain\\plain.exe")).size(), 1u);
  EXPECT_TRUE(normalizedTargets(QString()).empty());
}

TEST(TaskbarIcons, SynchronousLoadScalesToThePhysicalSize) {
  auto system = std::make_shared<FakeSystem>(QStringLiteral("explorer.exe"));
  system->add(kFirst);
  TaskbarIcons icons(system, /*async=*/false);
  const QPixmap pixmap = icons.icon(kFirst, 16, 1.5);
  ASSERT_FALSE(pixmap.isNull());
  EXPECT_EQ(pixmap.width(), 24);
  EXPECT_DOUBLE_EQ(pixmap.devicePixelRatio(), 1.5);
  EXPECT_TRUE(icons.icon(kFirst, 0, 1.0).isNull());
}

TEST(TaskbarIcons, TheImageIsTheCachedOneNotACopy) {
  auto system = std::make_shared<FakeSystem>(QStringLiteral("explorer.exe"));
  system->add(kFirst);
  TaskbarIcons icons(system, /*async=*/false);
  const QImage first = icons.image(kFirst, 32, 1.0);
  ASSERT_FALSE(first.isNull());
  EXPECT_EQ(first.size(), QSize(32, 32));
  EXPECT_EQ(icons.image(kFirst, 32, 1.0).constBits(), first.constBits());
}

TEST(TaskbarIcons, ASilentWindowIsAskedLessAndLessOften) {
  EXPECT_EQ(TaskbarIcons::retryDelayMs(0), 2000);
  EXPECT_EQ(TaskbarIcons::retryDelayMs(1), 4000);
  EXPECT_EQ(TaskbarIcons::retryDelayMs(2), 8000);
  EXPECT_EQ(TaskbarIcons::retryDelayMs(3), 16000);
  EXPECT_EQ(TaskbarIcons::retryDelayMs(4), 32000);
  EXPECT_EQ(TaskbarIcons::retryDelayMs(40), TaskbarIcons::kMaxRetryMs);
}

TEST(TaskbarPinIcons, ToastAumidIconIsCroppedAndPaddedWhenTheShellHasNone) {
  QTemporaryDir dir;
  QImage tile(40, 40, QImage::Format_ARGB32);
  tile.fill(Qt::transparent);
  // A 20x10 drawing inside a transparent tile margin.
  for (int y = 15; y < 25; ++y)
    for (int x = 10; x < 30; ++x) tile.setPixel(x, y, qRgba(255, 0, 0, 255));
  const QString path = dir.filePath(QStringLiteral("toast.png"));
  ASSERT_TRUE(tile.save(path));

  FakePins pins;
  pins.noShellIcon = true;
  pins.toastPath = path;
  const IconBitmap bitmap =
      loadPinnedIcon(pins, QStringLiteral("aumid:Unpackaged.Toast"), PinMetadata{}, 16);
  ASSERT_EQ(bitmap.width, 16);
  ASSERT_EQ(bitmap.height, 16);
  const QImage image(reinterpret_cast<const uchar*>(bitmap.bgra.constData()), 16, 16, 64,
                     QImage::Format_ARGB32);
  // The drawing fills the width and is centred vertically: 16x8 on a 16x16 canvas.
  EXPECT_EQ(qAlpha(image.pixel(8, 8)), 255);
  EXPECT_EQ(qAlpha(image.pixel(1, 8)), 255);
  EXPECT_EQ(qAlpha(image.pixel(8, 0)), 0);
  EXPECT_EQ(qAlpha(image.pixel(8, 15)), 0);

  // The shell's own icon wins, and only AUMID apps look at the toast registration.
  pins.noShellIcon = false;
  EXPECT_EQ(
      loadPinnedIcon(pins, QStringLiteral("aumid:Unpackaged.Toast"), PinMetadata{}, 16).bgra.at(0),
      '\x30');
  pins.noShellIcon = true;
  EXPECT_EQ(loadPinnedIcon(pins, QStringLiteral("path:c:\\x.exe"), PinMetadata{}, 16).bgra.at(0),
            '\x77');
  // No toast icon either: the generic application icon.
  pins.toastPath.reset();
  EXPECT_EQ(loadPinnedIcon(pins, QStringLiteral("aumid:Nothing"), PinMetadata{}, 16).bgra.at(0),
            '\x77');
}

// --- store and id helpers

TEST(TaskbarPinStore, SavesLoadsAndSignalsEveryChange) {
  QTemporaryDir dir;
  const QString file = dir.filePath(QStringLiteral("sub/taskbar_pinned.json"));
  PinStore store(file);
  store.load();
  EXPECT_TRUE(store.isEmpty());
  QSignalSpy spy(&store, &PinStore::pinnedAppsChanged);

  store.pin(QStringLiteral("a"), QJsonObject{{"title", "A"}});
  store.pin(QStringLiteral("b"), QJsonObject{{"title", "B"}, {"shortcut_path", "C:\\b.lnk"}}, 0);
  EXPECT_EQ(store.order(), (QStringList{"b", "a"}));
  EXPECT_EQ(store.shortcutPath(QStringLiteral("b")), QStringLiteral("C:\\b.lnk"));
  EXPECT_EQ(store.title(QStringLiteral("a")), QStringLiteral("A"));

  store.updateOrder({"b", "a"});  // unchanged: no signal
  store.updateOrder({"a", "b"});
  EXPECT_FALSE(store.unpin(QStringLiteral("missing")));
  EXPECT_TRUE(store.unpin(QStringLiteral("a")));

  ASSERT_EQ(spy.count(), 4);
  EXPECT_EQ(spy.at(0).at(0).toString(), QStringLiteral("pin"));
  EXPECT_EQ(spy.at(2).at(0).toString(), QStringLiteral("reorder"));
  EXPECT_EQ(spy.at(2).at(1).toString(), QString());
  EXPECT_EQ(spy.at(3).at(0).toString(), QStringLiteral("unpin"));
  // Pinning an id again moves it to the requested position.
  store.pin(QStringLiteral("c"), QJsonObject{{"title", "C"}});
  store.pin(QStringLiteral("c"), QJsonObject{{"title", "C"}}, 0);
  EXPECT_EQ(store.order(), (QStringList{"c", "b"}));

  PinStore reloaded(file);
  reloaded.load();
  EXPECT_EQ(reloaded.order(), (QStringList{"c", "b"}));
  EXPECT_TRUE(reloaded.contains(QStringLiteral("b")));
  EXPECT_FALSE(reloaded.contains(QStringLiteral("a")));
}

TEST(TaskbarPinStore, ACorruptFileIsKeptAsideAndThePinsStartEmpty) {
  QTemporaryDir dir;
  const QString file = dir.filePath(QStringLiteral("taskbar_pinned.json"));
  QFile broken(file);
  ASSERT_TRUE(broken.open(QIODevice::WriteOnly));
  broken.write("{not json");
  broken.close();
  PinStore store(file);
  store.load();
  EXPECT_TRUE(store.isEmpty());
  EXPECT_TRUE(store.order().isEmpty());
  EXPECT_FALSE(store.unreadable());
  QFile bad(file + QStringLiteral(".bad"));
  ASSERT_TRUE(bad.open(QIODevice::ReadOnly));
  EXPECT_EQ(bad.readAll(), QByteArray("{not json"));
  // The dock is not locked by a broken file: a new pin is saved.
  store.pin(QStringLiteral("a"), QJsonObject{{"title", "A"}});
  PinStore reloaded(file);
  reloaded.load();
  EXPECT_EQ(reloaded.order(), (QStringList{"a"}));
}

TEST(TaskbarPinStore, AFileHeldByAnotherProgramIsNotOverwrittenAndIsReadOnceFree) {
  QTemporaryDir dir;
  const QString file = dir.filePath(QStringLiteral("taskbar_pinned.json"));
  {
    PinStore writer(file);
    writer.load();
    writer.pin(QStringLiteral("a"), QJsonObject{{"title", "A"}});
    writer.pin(QStringLiteral("b"), QJsonObject{{"title", "B"}});
  }
  // Another program (a scan at sign-in) holds the file with no sharing.
  HANDLE held =
      CreateFileW(reinterpret_cast<const wchar_t*>(QDir::toNativeSeparators(file).utf16()),
                  GENERIC_READ, 0, nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
  ASSERT_NE(held, INVALID_HANDLE_VALUE);
  PinStore store(file);
  store.load();
  EXPECT_TRUE(store.unreadable());
  EXPECT_TRUE(store.isEmpty());
  QSignalSpy spy(&store, &PinStore::pinnedAppsChanged);
  // A pin made meanwhile must not replace the pins in the file.
  store.pin(QStringLiteral("c"), QJsonObject{{"title", "C"}});
  EXPECT_EQ(spy.count(), 0);
  CloseHandle(held);

  PinStore check(file);
  check.load();
  EXPECT_EQ(check.order(), (QStringList{"a", "b"}));
  store.load();
  EXPECT_FALSE(store.unreadable());
  EXPECT_EQ(store.order(), (QStringList{"a", "b"}));
  store.pin(QStringLiteral("c"), QJsonObject{{"title", "C"}});
  EXPECT_EQ(store.order(), (QStringList{"a", "b", "c"}));
}

TEST(TaskbarPinIds, UniqueIdsSplitIntoTypeValueAndArguments) {
  const UniqueIdParts mmc = parseUniqueId(QStringLiteral("path:C:\\Windows\\mmc.exe|eventvwr.msc"));
  EXPECT_EQ(mmc.type, QStringLiteral("path"));
  EXPECT_EQ(mmc.value, QStringLiteral("C:\\Windows\\mmc.exe"));
  EXPECT_EQ(mmc.args, QStringLiteral("eventvwr.msc"));
  const UniqueIdParts shell = parseUniqueId(QStringLiteral("explorer:shell:RecycleBinFolder"));
  EXPECT_EQ(shell.value, QStringLiteral("shell:RecycleBinFolder"));
  const UniqueIdParts clsid = parseUniqueId(QString::fromLatin1(kRecycleBinId));
  EXPECT_EQ(clsid.type, QStringLiteral("explorer"));
  EXPECT_EQ(clsid.value, QStringLiteral("::{645FF040-5081-101B-9F08-00AA002F954E}"));
  EXPECT_EQ(parseUniqueId(QStringLiteral("whatever")).type, QStringLiteral("unknown"));
  EXPECT_TRUE(isRecycleBinId(QStringLiteral("explorer:::{645ff040-5081-101b-9f08-00aa002f954e}")));
  EXPECT_FALSE(isRecycleBinId(QStringLiteral("explorer:C:\\Work")));
}

TEST(TaskbarPinIds, ToolFilesComeFromHostArguments) {
  QTemporaryDir dir;
  const QString tool = dir.filePath(QStringLiteral("tool.msc"));
  QFile file(tool);
  ASSERT_TRUE(file.open(QIODevice::WriteOnly));
  file.close();
  QFile applet(dir.filePath(QStringLiteral("main.cpl")));
  ASSERT_TRUE(applet.open(QIODevice::WriteOnly));
  applet.close();
  const QString system32 = dir.path();

  EXPECT_EQ(QDir::cleanPath(toolFileFromArguments(
                QStringLiteral("\"") + tool + QStringLiteral("\" /s"), system32)),
            tool);
  // Relative names resolve against System32; a rundll32 argument lists the file after a comma.
  EXPECT_EQ(QDir::cleanPath(toolFileFromArguments(QStringLiteral("tool.msc"), system32)), tool);
  EXPECT_EQ(QDir::cleanPath(toolFileFromArguments(
                QStringLiteral("shell32.dll,Control_RunDLL main.cpl,,1"), system32)),
            dir.filePath(QStringLiteral("main.cpl")));
  EXPECT_TRUE(toolFileFromArguments(QStringLiteral("missing.msc"), system32).isEmpty());
  EXPECT_TRUE(toolFileFromArguments(QString(), system32).isEmpty());
}

TEST(PackageLogo, TheManifestNamesTheLogoOfTheRightApplication) {
  const QByteArray manifest = R"(<?xml version="1.0" encoding="utf-8"?>
<Package xmlns="http://schemas.microsoft.com/appx/manifest/foundation/windows10"
         xmlns:uap="http://schemas.microsoft.com/appx/manifest/uap/windows10">
  <Applications>
    <Application Id="Other" Executable="other.exe">
      <uap:VisualElements DisplayName="Other" Square44x44Logo="Assets\Other.png" />
    </Application>
    <Application Id="ChatGPT" Executable="app\ChatGPT.exe">
      <uap:VisualElements DisplayName="ChatGPT" Square150x150Logo="Assets\Tile.png"
                          Square44x44Logo="Assets\AppList.png" />
    </Application>
  </Applications>
</Package>)";
  EXPECT_EQ(manifestLogo(manifest, QStringLiteral("ChatGPT")),
            QStringLiteral("Assets\\AppList.png"));
  EXPECT_EQ(manifestLogo(manifest, QStringLiteral("other")), QStringLiteral("Assets\\Other.png"));
  EXPECT_TRUE(manifestLogo(manifest, QStringLiteral("Missing")).isEmpty());
  EXPECT_TRUE(manifestLogo("not xml", QStringLiteral("ChatGPT")).isEmpty());
}

TEST(PackageLogo, PicksTheUnplatedVariantForADarkSurfaceAtTheNextSizeUp) {
  const QStringList files{
      QStringLiteral("AppList.png"),
      QStringLiteral("AppList.scale-200.png"),
      QStringLiteral("AppList.targetsize-48.png"),
      QStringLiteral("AppList.targetsize-48_altform-lightunplated.png"),
      QStringLiteral("AppList.targetsize-48_altform-unplated.png"),
      QStringLiteral("AppList.targetsize-256_altform-unplated.png"),
      QStringLiteral("AppList.targetsize-96_altform-unplated.png"),
      QStringLiteral("AppList.targetsize-256_altform-unplated_contrast-black.png"),
      QStringLiteral("Other.targetsize-128_altform-unplated.png"),
  };
  const QString base = QStringLiteral("AppList");
  const QString png = QStringLiteral("png");
  EXPECT_EQ(pickLogoAsset(files, base, png, 64, false),
            QStringLiteral("AppList.targetsize-96_altform-unplated.png"));
  EXPECT_EQ(pickLogoAsset(files, base, png, 300, false),
            QStringLiteral("AppList.targetsize-256_altform-unplated.png"));
  EXPECT_EQ(pickLogoAsset(files, base, png, 32, true),
            QStringLiteral("AppList.targetsize-48_altform-lightunplated.png"));
  // No unplated variant: the plated logo, then the scaled one.
  EXPECT_EQ(pickLogoAsset({QStringLiteral("AppList.targetsize-48.png"),
                           QStringLiteral("AppList.scale-200.png")},
                          base, png, 80, false),
            QStringLiteral("AppList.scale-200.png"));
  EXPECT_TRUE(pickLogoAsset({QStringLiteral("Other.png")}, base, png, 48, false).isEmpty());
}

TEST(TaskbarIcons, SamePictureTellsARescaledCopyFromAnotherPicture) {
  const auto draw = [](int size, QColor fill, bool circle) {
    QImage image(size, size, QImage::Format_ARGB32);
    image.fill(Qt::transparent);
    for (int y = 0; y < size; ++y) {
      for (int x = 0; x < size; ++x) {
        const double dx = x + 0.5 - size / 2.0;
        const double dy = y + 0.5 - size / 2.0;
        const bool in = circle ? dx * dx + dy * dy < size * size / 9.0 : (x < size / 2);
        if (in) image.setPixelColor(x, y, fill);
      }
    }
    IconBitmap bitmap;
    bitmap.width = bitmap.height = size;
    bitmap.bgra = QByteArray(reinterpret_cast<const char*>(image.constBits()),
                             static_cast<qsizetype>(image.sizeInBytes()));
    return bitmap;
  };
  const IconBitmap own = draw(32, QColor(30, 120, 220), true);
  EXPECT_TRUE(samePicture(own, draw(128, QColor(30, 120, 220), true)));
  EXPECT_FALSE(samePicture(own, draw(128, QColor(30, 120, 220), false)));
  EXPECT_FALSE(samePicture(own, draw(128, QColor(240, 200, 20), true)));
  EXPECT_FALSE(samePicture(own, IconBitmap{}));
}

TEST(JumpList, FileIdsAreTheShellsCrc64OfTheAppId) {
  // File Explorer's, as every jump list tool knows it.
  EXPECT_EQ(jumpListFileId(QStringLiteral("Microsoft.Windows.Explorer")),
            QStringLiteral("f01b4d95cf55d32a"));
  EXPECT_EQ(jumpListFileId(QStringLiteral("microsoft.windows.explorer")),
            QStringLiteral("f01b4d95cf55d32a"));  // case does not matter
}

TEST(JumpList, AnAppWithoutAnIdIsFiledUnderItsPathOrItsKnownFolder) {
  const std::vector<std::pair<QString, QString>> folders{
      {QStringLiteral("C:\\Program Files (x86)"),
       QStringLiteral("{7C5A40EF-A0FB-4BFC-874A-C0F2E0B9FA8E}")},
      {QStringLiteral("C:\\Program Files"),
       QStringLiteral("{6D809377-6AF0-444B-8957-A3773F02200E}")}};
  EXPECT_EQ(
      implicitAppIds(QStringLiteral("C:\\Program Files (x86)\\Tool\\tool.exe"), folders),
      (QStringList{QStringLiteral("C:\\Program Files (x86)\\Tool\\tool.exe"),
                   QStringLiteral("{7C5A40EF-A0FB-4BFC-874A-C0F2E0B9FA8E}\\Tool\\tool.exe")}));
  EXPECT_EQ(implicitAppIds(QStringLiteral("D:\\apps\\a.exe"), folders),
            (QStringList{QStringLiteral("D:\\apps\\a.exe")}));
  EXPECT_TRUE(implicitAppIds(QString(), folders).isEmpty());
}

namespace {

QByteArray u32(quint32 value) {
  QByteArray bytes(4, '\0');
  qToLittleEndian(value, bytes.data());
  return bytes;
}

// A link for the fake reader: "L", its length byte, then the title.
QByteArray fakeLink(const QString& title) {
  const QByteArray clsid = QByteArray::fromHex("0114020000000000c000000000000046");
  const QByteArray text = title.toUtf8();
  return clsid + QByteArray("L") + char(text.size()) + text;
}

std::optional<std::pair<qsizetype, JumpItem>> readFakeLink(const QByteArray& data, qsizetype at) {
  if (at + 2 > data.size() || data.at(at) != 'L') return std::nullopt;
  const int length = static_cast<unsigned char>(data.at(at + 1));
  JumpItem item;
  item.title = QString::fromUtf8(data.mid(at + 2, length));
  return std::make_pair(qsizetype(2 + length), item);
}

}  // namespace

TEST(JumpList, CustomDestinationsGiveCategoriesKnownListsAndTasks) {
  QByteArray file = u32(2) + u32(3) + u32(0);
  // A custom category "Most visited" with two links.
  const QString name = QStringLiteral("Most visited");
  QByteArray named(2, '\0');
  qToLittleEndian(static_cast<quint16>(name.size()), named.data());
  for (const QChar ch : name) {
    QByteArray unit(2, '\0');
    qToLittleEndian(static_cast<quint16>(ch.unicode()), unit.data());
    named += unit;
  }
  file += u32(0) + named + u32(2) + fakeLink(QStringLiteral("a")) + fakeLink(QStringLiteral("b")) +
          u32(0xBABFFBAB);
  file += u32(1) + u32(2) + u32(0xBABFFBAB);  // Recent goes here
  file += u32(2) + u32(1) + fakeLink(QStringLiteral("New window")) + u32(0xBABFFBAB);
  const auto categories = parseCustomDestinations(file, readFakeLink);
  ASSERT_EQ(categories.size(), 3u);
  EXPECT_EQ(categories[0].kind, CustomCategory::Kind::Custom);
  EXPECT_EQ(categories[0].name, name);
  ASSERT_EQ(categories[0].items.size(), 2u);
  EXPECT_EQ(categories[0].items[1].title, QStringLiteral("b"));
  EXPECT_EQ(categories[1].kind, CustomCategory::Kind::Known);
  EXPECT_EQ(categories[1].known, 2);
  EXPECT_EQ(categories[2].kind, CustomCategory::Kind::Tasks);
  EXPECT_EQ(categories[2].items.front().title, QStringLiteral("New window"));

  // Damage after the first category: what came before is kept.
  QByteArray broken = file;
  broken.truncate(file.indexOf(u32(1) + u32(2)) + 6);
  EXPECT_EQ(parseCustomDestinations(broken, readFakeLink).size(), 1u);
  EXPECT_TRUE(parseCustomDestinations(QByteArray("junk"), readFakeLink).empty());
}

TEST(JumpList, DestListEntriesGiveStreamPinAndPath) {
  const auto entry = [](qint32 stream, qint32 pin, qint64 used, const QString& path) {
    QByteArray bytes(130, '\0');
    qToLittleEndian(stream, bytes.data() + 0x58);
    qToLittleEndian(used, bytes.data() + 0x64);
    qToLittleEndian(pin, bytes.data() + 0x6C);
    qToLittleEndian(static_cast<quint16>(path.size()), bytes.data() + 0x80);
    for (const QChar ch : path) {
      QByteArray unit(2, '\0');
      qToLittleEndian(static_cast<quint16>(ch.unicode()), unit.data());
      bytes += unit;
    }
    return bytes + QByteArray(4, '\0');
  };
  QByteArray stream = u32(4) + u32(2) + QByteArray(24, '\0');
  stream += entry(0x1a, -1, 200, QStringLiteral("C:\\docs\\a.txt"));
  stream += entry(0x1b, 0, 100, QStringLiteral("C:\\docs\\pinned.txt"));
  const auto entries = parseDestList(stream);
  ASSERT_EQ(entries.size(), 2u);
  EXPECT_EQ(entries[0].stream, 0x1a);
  EXPECT_EQ(entries[0].pinOrder, -1);
  EXPECT_EQ(entries[0].lastUsed, 200);
  EXPECT_EQ(entries[0].path, QStringLiteral("C:\\docs\\a.txt"));
  EXPECT_EQ(entries[1].pinOrder, 0);
  // Windows 11 writes version 6 in the same layout.
  QByteArray six = stream;
  qToLittleEndian(quint32(6), six.data());
  EXPECT_EQ(parseDestList(six).size(), 2u);
  EXPECT_TRUE(parseDestList(u32(1) + u32(1)).empty());  // Windows 7's layout: not read
}

TEST(JumpList, DISABLED_ReadsTheJumpListsOfThisPc) {
  // A manual check against the real files: --gtest_also_run_disabled_tests. WAKU_JUMP_IDS lists
  // app ids or program paths, separated by semicolons.
  const QStringList apps =
      qEnvironmentVariable("WAKU_JUMP_IDS").split(QLatin1Char(';'), Qt::SkipEmptyParts);
  const auto folders = knownFolderIds();
  // WAKU_JUMP_PIN: "<unique id>|<exe>|<shortcut>", read through the real pin support.
  if (const QStringList pin = qEnvironmentVariable("WAKU_JUMP_PIN").split(QLatin1Char('|'));
      pin.size() == 3) {
    const JumpList list = makeWin32PinSupport()->jumpList(pin[0], pin[1], pin[2], 5);
    for (const JumpSection& section : list.sections)
      std::fprintf(stderr, "  pin == %s (%zu)\n", qPrintable(section.title), section.items.size());
  }
  for (const QString& app : apps) {
    QStringList ids{app};
    if (app.contains(QLatin1Char('\\'))) ids = implicitAppIds(app, folders);
    const JumpList list = readJumpList(ids, 5);
    std::fprintf(stderr, "### %s\n", qPrintable(app));
    for (const JumpSection& section : list.sections) {
      std::fprintf(stderr, "  == %s\n", qPrintable(section.title));
      for (const JumpItem& item : section.items) {
        std::fprintf(stderr, "     %s%s | %s %s\n", item.separator ? "[sep] " : "",
                     qPrintable(item.title), qPrintable(item.path),
                     qPrintable(item.arguments.left(60)));
      }
    }
  }
}
