#include "features/audio/qml/audio_peak_meter.h"

#include <algorithm>

namespace waku::audio {

namespace {

AudioPeakMeter::ReaderFactory& factory() {
  static AudioPeakMeter::ReaderFactory instance;
  return instance;
}

}  // namespace

void AudioPeakMeter::setReaderFactory(ReaderFactory f) { factory() = std::move(f); }

AudioPeakMeter::AudioPeakMeter(QObject* parent) : QObject(parent) {
  timer_.setInterval(33);
  timer_.setTimerType(Qt::PreciseTimer);
  connect(&timer_, &QTimer::timeout, this, &AudioPeakMeter::sample);
  // Start once the QML properties are set, not with the defaults.
  QTimer::singleShot(0, this, &AudioPeakMeter::restart);
}

AudioPeakMeter::~AudioPeakMeter() = default;

void AudioPeakMeter::setInput(bool input) {
  if (input == input_) return;
  input_ = input;
  emit inputChanged();
  reader_.reset();
  restart();
}

void AudioPeakMeter::setEnabled(bool enabled) {
  if (enabled == enabled_) return;
  enabled_ = enabled;
  emit enabledChanged();
  restart();
}

void AudioPeakMeter::setInterval(int ms) {
  ms = std::clamp(ms, 8, 1000);
  if (ms == timer_.interval()) return;
  timer_.setInterval(ms);
  emit intervalChanged();
}

void AudioPeakMeter::restart() {
  if (!enabled_) {
    timer_.stop();
    reader_.reset();
    publish({});
    return;
  }
  if (!reader_) {
    const AudioFlow flow = input_ ? AudioFlow::Capture : AudioFlow::Render;
    reader_ = factory() ? factory()(flow) : createSystemPeakReader(flow);
  }
  if (!timer_.isActive()) timer_.start();
  sample();
}

void AudioPeakMeter::sample() {
  if (!reader_) return;
  const std::vector<float> values = reader_->channelPeaks();
  QList<qreal> peaks;
  peaks.reserve(static_cast<qsizetype>(values.size()));
  for (float v : values) peaks.append(static_cast<qreal>(v));
  publish(std::move(peaks));
}

void AudioPeakMeter::publish(QList<qreal> peaks) {
  for (qreal& p : peaks) p = std::clamp(p, 0.0, 1.0);
  if (peaks == peaks_) return;
  peaks_ = std::move(peaks);
  peak_ = peaks_.isEmpty() ? 0.0 : *std::max_element(peaks_.begin(), peaks_.end());
  emit peaksChanged();
}

}  // namespace waku::audio
