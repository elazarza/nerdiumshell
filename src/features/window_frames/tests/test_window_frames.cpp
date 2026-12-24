#include <gtest/gtest.h>

#include <QCoreApplication>

#include "features/window_frames/qml/window_frames.h"
#include "features/window_frames/testing/fake_frame_painter.h"

namespace waku::window_frames {
namespace {

const QColor kActive("#ff9f0a");
const QColor kOther("#2c2c2e");
const QColor kCaption("#1c1c1e");
const QColor kText("#f5f5f7");

class WindowFramesTest : public ::testing::Test {
 protected:
  void SetUp() override {
    fake.open = {1, 2};
    fake.front = 2;
    frames = std::make_unique<WindowFrames>(std::make_unique<FakeFramePainter>(fake), nullptr);
    frames->setActiveBorder(kActive);
    frames->setBorder(kOther);
    frames->setCaption(kCaption);
    frames->setCaptionText(kText);
  }
  static void settle() { QCoreApplication::processEvents(); }

  FakeFrames fake;
  std::unique_ptr<WindowFrames> frames;
};

TEST_F(WindowFramesTest, PaintsNothingUntilEnabled) {
  settle();
  EXPECT_EQ(fake.paints, 0);
  EXPECT_FALSE(fake.appeared);
}

TEST_F(WindowFramesTest, PaintsEveryWindowOnceAndTheFrontOneInItsColour) {
  frames->setEnabled(true);
  settle();
  EXPECT_EQ(fake.paints, 2);
  EXPECT_EQ(fake.painted[1], (FrameColors{kOther, kCaption, kText}));
  EXPECT_EQ(fake.painted[2], (FrameColors{kActive, kCaption, kText}));
}

TEST_F(WindowFramesTest, FollowsTheFrontWindowAndNewOnes) {
  frames->setEnabled(true);
  settle();
  fake.activated(1);
  EXPECT_EQ(fake.painted[1].border, kActive);
  EXPECT_EQ(fake.painted[2].border, kOther);
  fake.appeared(3);  // not a window with a frame
  EXPECT_FALSE(fake.painted.contains(3));
  fake.open.insert(3);
  fake.appeared(3);
  EXPECT_EQ(fake.painted[3].border, kOther);
}

TEST_F(WindowFramesTest, AThemeChangePaintsAgain) {
  frames->setEnabled(true);
  settle();
  frames->setActiveBorder(Qt::green);
  frames->setCaption(Qt::black);
  settle();
  EXPECT_EQ(fake.paints, 4);
  EXPECT_EQ(fake.painted[2], (FrameColors{QColor(Qt::green), QColor(Qt::black), kText}));
}

TEST_F(WindowFramesTest, GivesWindowsItsColoursBackWhenOffAndWhenGone) {
  frames->setEnabled(true);
  settle();
  frames->setEnabled(false);
  settle();
  EXPECT_EQ(fake.painted[1], FrameColors{});
  EXPECT_EQ(fake.painted[2], FrameColors{});
  EXPECT_FALSE(fake.appeared);

  frames->setEnabled(true);
  settle();
  EXPECT_EQ(fake.painted[2].border, kActive);
  frames.reset();
  EXPECT_EQ(fake.painted[2], FrameColors{});
}

}  // namespace
}  // namespace waku::window_frames
