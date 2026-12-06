#pragma once

#include <QtQml/qqmlregistration.h>

#include <QColor>
#include <QImage>
#include <QList>
#include <QObject>
#include <QQmlParserStatus>
#include <QRect>
#include <QUrl>
#include <memory>

namespace waku::quickshell_io {

// Quickshell's ColorQuantizer: the prevalent colours of an image, for shells that theme
// themselves from the wallpaper. Median cut: the pixels are split `depth` times along the colour
// channel with the widest range, and each of the 2^depth boxes gives its average colour, most
// populous box first. The image is scaled to `rescaleSize` (0: no scaling) and optionally cropped
// to `imageRect` first; the work runs on a pool thread and `colors` updates when it is done.
//
//     ColorQuantizer { source: Qt.resolvedUrl("wall.png"); depth: 3; rescaleSize: 64 }
class ColorQuantizer : public QObject, public QQmlParserStatus {
  Q_OBJECT
  Q_INTERFACES(QQmlParserStatus)
  QML_ELEMENT
  Q_PROPERTY(QList<QColor> colors READ colors NOTIFY colorsChanged FINAL)
  Q_PROPERTY(QUrl source READ source WRITE setSource NOTIFY sourceChanged FINAL)
  Q_PROPERTY(qreal depth READ depth WRITE setDepth NOTIFY depthChanged FINAL)
  Q_PROPERTY(QRect imageRect READ imageRect WRITE setImageRect RESET resetImageRect NOTIFY
                 imageRectChanged FINAL)
  Q_PROPERTY(
      qreal rescaleSize READ rescaleSize WRITE setRescaleSize NOTIFY rescaleSizeChanged FINAL)

 public:
  explicit ColorQuantizer(QObject* parent = nullptr);
  ~ColorQuantizer() override;

  QList<QColor> colors() const { return colors_; }
  QUrl source() const { return source_; }
  void setSource(const QUrl& source);
  qreal depth() const { return depth_; }
  void setDepth(qreal depth);
  QRect imageRect() const { return imageRect_; }
  void setImageRect(const QRect& rect);
  void resetImageRect();
  qreal rescaleSize() const { return rescaleSize_; }
  void setRescaleSize(qreal size);

  void classBegin() override {}
  void componentComplete() override;

  // The quantization itself, on the calling thread (tests use it directly).
  static QList<QColor> quantize(const QImage& image, int depth);

 signals:
  void colorsChanged();
  void sourceChanged();
  void depthChanged();
  void imageRectChanged();
  void rescaleSizeChanged();

 private:
  void schedule();
  void run();

  QList<QColor> colors_;
  QUrl source_;
  qreal depth_ = 0;
  QRect imageRect_;
  qreal rescaleSize_ = 0;
  bool complete_ = false;
  bool pending_ = false;
  // Shared with the pool job: it publishes only while the generation it started with is current.
  std::shared_ptr<int> generation_;
};

}  // namespace waku::quickshell_io
