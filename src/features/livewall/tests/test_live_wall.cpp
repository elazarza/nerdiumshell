#include <gtest/gtest.h>

#include <QSignalSpy>
#include <QWindow>
#include <map>
#include <set>

#include "features/livewall/desktop_layer.h"
#include "features/livewall/live_wall_rules.h"
#include "features/livewall/qml/live_wall_service.h"

using namespace waku::livewall;

TEST(LiveWallRules, MediaKindByExtension) {
  EXPECT_EQ(mediaKind(QStringLiteral("C:/w/rain.GIF")), QStringLiteral("gif"));
  EXPECT_EQ(mediaKind(QStringLiteral("C:/w/sea.mp4")), QStringLiteral("video"));
  EXPECT_EQ(mediaKind(QStringLiteral("C:/w/sea.webm")), QStringLiteral("video"));
  EXPECT_EQ(mediaKind(QStringLiteral("C:/w/hill.jpg")), QStringLiteral("image"));
  EXPECT_EQ(mediaKind(QStringLiteral("C:/w/notes.txt")), QString());
}

TEST(LiveWallRules, AWindowCoversTheWorkAreaNotTheFullScreen) {
  const QRect work(0, 0, 1920, 1040);                      // a 1080 screen with a bar at the bottom
  EXPECT_TRUE(coversArea(QRect(0, 0, 1920, 1040), work));  // maximised
  EXPECT_TRUE(coversArea(QRect(-8, -8, 1936, 1056), work));  // maximised with its borders
  EXPECT_FALSE(coversArea(QRect(100, 100, 800, 600), work));
  EXPECT_FALSE(coversArea(QRect(0, 0, 1920, 1000), work));
}

TEST(LiveWallRules, AnyReasonPauses) {
  PauseInputs in;
  EXPECT_FALSE(shouldPause(in));
  in.covered = true;
  EXPECT_TRUE(shouldPause(in));
  in.pauseWhenCovered = false;  // the user wants it running behind windows
  EXPECT_FALSE(shouldPause(in));
  in.onBattery = true;
  EXPECT_FALSE(shouldPause(in));  // only when pauseOnBattery
  in.pauseOnBattery = true;
  EXPECT_TRUE(shouldPause(in));
  for (bool PauseInputs::* reason :
       {&PauseInputs::locked, &PauseInputs::displayOff, &PauseInputs::busy}) {
    PauseInputs one;
    one.*reason = true;
    EXPECT_TRUE(shouldPause(one));
  }
}

TEST(LiveWallRules, CoverCropsTheOverflowEvenly) {
  // A 16:9 video on a 21:9 screen: full width, the height cropped top and bottom.
  const QRectF r = coverSourceRect(QSizeF(1920, 1080), QSizeF(2560, 1080));
  EXPECT_DOUBLE_EQ(r.width(), 1920.0);
  EXPECT_NEAR(r.height(), 810.0, 0.01);
  EXPECT_NEAR(r.top(), 135.0, 0.01);
  // A 4:3 picture on a 16:9 screen: full width... cropped in height.
  const QRectF s = coverSourceRect(QSizeF(1600, 1200), QSizeF(1920, 1080));
  EXPECT_DOUBLE_EQ(s.width(), 1600.0);
  EXPECT_NEAR(s.height(), 900.0, 0.01);
  // Nothing to fit: the whole source.
  EXPECT_EQ(coverSourceRect(QSizeF(10, 10), QSizeF(0, 0)), QRectF(0, 0, 10, 10));
}

namespace {

class FakeLayer final : public DesktopLayer {
 public:
  bool attach(std::uintptr_t window, std::uintptr_t monitor) override {
    attachedTo[window] = monitor;
    ++attaches;
    return true;
  }
  void detach(std::uintptr_t window) override { attachedTo.erase(window); }
  bool attached(std::uintptr_t window) const override {
    return attachedTo.count(window) != 0 && !lostAll;
  }
  std::uintptr_t monitorOf(std::uintptr_t) const override { return 7; }
  bool covered(std::uintptr_t monitor) const override {
    return coveredMonitors.count(monitor) != 0;
  }
  bool busy() const override { return isBusy; }

  std::map<std::uintptr_t, std::uintptr_t> attachedTo;
  std::set<std::uintptr_t> coveredMonitors;
  bool isBusy = false;
  bool lostAll = false;
  int attaches = 0;
};

class FakeEvents final : public SystemEvents {
 public:
  bool locked() const override { return isLocked; }
  bool displayOff() const override { return false; }
  bool onBattery() const override { return battery; }
  bool isLocked = false;
  bool battery = false;
};

struct Rig {
  FakeLayer* layer = nullptr;
  FakeEvents* events = nullptr;
  SystemEventCallbacks callbacks;
  std::unique_ptr<LiveWall> service;

  Rig() {
    auto layerOwned = std::make_unique<FakeLayer>();
    layer = layerOwned.get();
    LiveWall::Deps deps;
    deps.layer = std::move(layerOwned);
    deps.events = [this](SystemEventCallbacks cb) {
      callbacks = std::move(cb);
      auto owned = std::make_unique<FakeEvents>();
      events = owned.get();
      return owned;
    };
    deps.scanMs = 100000;  // the tests call scanNow()
    service = std::make_unique<LiveWall>(std::move(deps));
  }
};

}  // namespace

TEST(LiveWallService, AttachedWindowsPauseWhileTheirScreenIsCovered) {
  Rig rig;
  QWindow window;
  ASSERT_TRUE(rig.service->attach(&window));
  EXPECT_EQ(rig.layer->attachedTo.size(), 1u);
  EXPECT_FALSE(rig.service->paused(&window));

  QSignalSpy revisions(rig.service.get(), &LiveWall::revisionChanged);
  rig.layer->coveredMonitors.insert(7);
  rig.service->scanNow();
  EXPECT_TRUE(rig.service->paused(&window));
  EXPECT_EQ(revisions.count(), 1);
  rig.service->scanNow();  // nothing changed: no new revision
  EXPECT_EQ(revisions.count(), 1);

  rig.service->setPauseWhenCovered(false);
  rig.service->scanNow();
  EXPECT_FALSE(rig.service->paused(&window));
}

TEST(LiveWallService, LockingBusyAndBatteryPause) {
  Rig rig;
  QWindow window;
  rig.service->attach(&window);
  rig.events->isLocked = true;
  rig.callbacks.locked(true);
  EXPECT_TRUE(rig.service->paused(&window));
  rig.events->isLocked = false;
  rig.callbacks.locked(false);
  EXPECT_FALSE(rig.service->paused(&window));

  rig.layer->isBusy = true;  // a fullscreen game or presentation mode
  rig.service->scanNow();
  EXPECT_TRUE(rig.service->paused(&window));
  rig.layer->isBusy = false;
  rig.service->scanNow();

  rig.events->battery = true;
  rig.callbacks.onBattery(true);
  EXPECT_FALSE(rig.service->paused(&window));
  rig.service->setPauseOnBattery(true);
  EXPECT_TRUE(rig.service->paused(&window));
}

TEST(LiveWallService, AWindowLostWithItsWorkerWIsAttachedAgain) {
  Rig rig;
  QWindow window;
  rig.service->attach(&window);
  EXPECT_EQ(rig.layer->attaches, 1);
  rig.layer->lostAll = true;  // Explorer restarted
  rig.service->scanNow();
  EXPECT_EQ(rig.layer->attaches, 2);
  rig.callbacks.explorerRestarted();  // the broadcast reattaches too, after a moment
  rig.layer->lostAll = false;
  rig.service->detach(&window);
  EXPECT_TRUE(rig.layer->attachedTo.empty());
}

TEST(LiveWallService, WithoutALiveDesktopNothingIsAttached) {
  LiveWall::Deps deps;
  deps.available = false;
  LiveWall service(std::move(deps));
  QWindow window;
  EXPECT_FALSE(service.available());
  EXPECT_FALSE(service.attach(&window));
  EXPECT_FALSE(service.paused(&window));
  EXPECT_EQ(service.mediaKind(QStringLiteral("a.gif")), QStringLiteral("gif"));
}
