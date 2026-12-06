#pragma once

#include <QtQml/qqmlregistration.h>

#include <QList>
#include <QObject>
#include <QTimer>
#include <functional>
#include <memory>

#include "features/audio/audio_meter.h"

namespace waku::audio {

// Live peak levels of the default output or input, for level meters and visualizers. While
// `enabled`, it reads the endpoint's meter every `interval` ms; `peaks` holds one value per
// channel (0 to 1) and `peak` the largest. Disabled, it reads nothing and the values drop to 0.
//
//     AudioPeakMeter { id: meter; input: false }
//     Rectangle { width: 100 * meter.peak; height: 4 }
class AudioPeakMeter : public QObject {
  Q_OBJECT
  QML_ELEMENT
  Q_PROPERTY(bool input READ input WRITE setInput NOTIFY inputChanged FINAL)
  Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged FINAL)
  Q_PROPERTY(int interval READ interval WRITE setInterval NOTIFY intervalChanged FINAL)
  // qreal, not float: QML maps QList<qreal> to list<real> without a conversion.
  Q_PROPERTY(QList<qreal> peaks READ peaks NOTIFY peaksChanged FINAL)
  Q_PROPERTY(qreal peak READ peak NOTIFY peaksChanged FINAL)

 public:
  using ReaderFactory = std::function<std::unique_ptr<PeakReader>(AudioFlow)>;

  explicit AudioPeakMeter(QObject* parent = nullptr);
  ~AudioPeakMeter() override;

  bool input() const { return input_; }
  void setInput(bool input);
  bool enabled() const { return enabled_; }
  void setEnabled(bool enabled);
  int interval() const { return timer_.interval(); }
  void setInterval(int ms);
  QList<qreal> peaks() const { return peaks_; }
  qreal peak() const { return peak_; }

  // Tests replace the Windows reader; reset with an empty factory.
  static void setReaderFactory(ReaderFactory factory);

 signals:
  void inputChanged();
  void enabledChanged();
  void intervalChanged();
  void peaksChanged();

 private:
  void restart();
  void sample();
  void publish(QList<qreal> peaks);

  bool input_ = false;
  bool enabled_ = true;
  QTimer timer_;
  std::unique_ptr<PeakReader> reader_;
  QList<qreal> peaks_;
  qreal peak_ = 0.0;
};

}  // namespace waku::audio
