// AudioPeakMeter with a fake reader, and PwNodePeakMonitor over it.
#include <gtest/gtest.h>

#include <QQmlComponent>
#include <QQmlEngine>
#include <QTest>
#include <memory>

#include "features/audio/qml/audio_peak_meter.h"

using namespace waku::audio;

namespace {

struct FakeReader : PeakReader {
  AudioFlow flow;
  explicit FakeReader(AudioFlow f) : flow(f) {}
  std::vector<float> channelPeaks() override {
    return flow == AudioFlow::Render ? std::vector<float>{0.25f, 0.75f} : std::vector<float>{0.5f};
  }
};

struct FakeFactory {
  FakeFactory() {
    AudioPeakMeter::setReaderFactory([](AudioFlow f) { return std::make_unique<FakeReader>(f); });
  }
  ~FakeFactory() { AudioPeakMeter::setReaderFactory({}); }
};

}  // namespace

TEST(AudioPeakMeter, ReadsChannelsAndThePeak) {
  FakeFactory fake;
  AudioPeakMeter meter;
  ASSERT_TRUE(QTest::qWaitFor([&] { return meter.peaks().size() == 2; }, 2000));
  EXPECT_DOUBLE_EQ(meter.peak(), 0.75);
  meter.setInput(true);
  EXPECT_EQ(meter.peaks().size(), 1);
  EXPECT_DOUBLE_EQ(meter.peak(), 0.5);
  meter.setEnabled(false);
  EXPECT_TRUE(meter.peaks().isEmpty());
  EXPECT_DOUBLE_EQ(meter.peak(), 0.0);
}

TEST(AudioPeakMeter, PwNodePeakMonitorFollowsTheNodeKind) {
  FakeFactory fake;
  QQmlEngine engine;
  QQmlComponent component(&engine);
  component.setData(R"(
import QtQuick
import Quickshell.Services.Pipewire
Item {
    QtObject { id: sink; property string kind: "sink" }
    QtObject { id: source; property string kind: "source" }
    PwNodePeakMonitor { id: out; node: sink }
    PwNodePeakMonitor { id: mic; node: source }
    PwNodePeakMonitor { id: none }
    property real outPeak: out.peak
    property int outChannels: out.channels.length
    property int firstChannel: out.channels.length > 0 ? out.channels[0] : -1
    property real micPeak: mic.peak
    property int nonePeaks: none.peaks.length
    property int frontRight: PwAudioChannel.FrontRight
    property int audioSink: PwNodeType.AudioSink
    property int active: PwLinkState.Active
}
)",
                    QUrl(QStringLiteral("file:///peak.qml")));
  ASSERT_FALSE(component.isError()) << qPrintable(component.errorString());
  std::unique_ptr<QObject> root(component.create());
  ASSERT_NE(root, nullptr);
  ASSERT_TRUE(QTest::qWaitFor([&] { return root->property("outChannels").toInt() == 2; }, 2000));
  EXPECT_DOUBLE_EQ(root->property("outPeak").toDouble(), 0.75);
  EXPECT_EQ(root->property("firstChannel").toInt(), 3);
  EXPECT_DOUBLE_EQ(root->property("micPeak").toDouble(), 0.5);
  EXPECT_EQ(root->property("nonePeaks").toInt(), 0);
  EXPECT_EQ(root->property("frontRight").toInt(), 4);
  EXPECT_EQ(root->property("audioSink").toInt(), 17);
  EXPECT_EQ(root->property("active").toInt(), 4);
}
