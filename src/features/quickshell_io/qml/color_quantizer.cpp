#include "features/quickshell_io/qml/color_quantizer.h"

#include <QCoreApplication>
#include <QImageReader>
#include <QPointer>
#include <QThreadPool>
#include <QTimer>
#include <algorithm>
#include <array>
#include <vector>

namespace waku::quickshell_io {

namespace {

using Pixel = std::array<int, 3>;

struct Box {
  std::vector<Pixel> pixels;

  int widestChannel() const {
    std::array<int, 3> lo{255, 255, 255};
    std::array<int, 3> hi{0, 0, 0};
    for (const Pixel& p : pixels) {
      for (int c = 0; c < 3; ++c) {
        lo[c] = std::min(lo[c], p[c]);
        hi[c] = std::max(hi[c], p[c]);
      }
    }
    int best = 0;
    for (int c = 1; c < 3; ++c) {
      if (hi[c] - lo[c] > hi[best] - lo[best]) best = c;
    }
    return best;
  }

  QColor average() const {
    long long sum[3] = {0, 0, 0};
    for (const Pixel& p : pixels) {
      for (int c = 0; c < 3; ++c) sum[c] += p[c];
    }
    const auto n = static_cast<long long>(std::max<size_t>(1, pixels.size()));
    return QColor(static_cast<int>(sum[0] / n), static_cast<int>(sum[1] / n),
                  static_cast<int>(sum[2] / n));
  }
};

QImage loadImage(const QUrl& source) {
  const QString path = source.isLocalFile()                      ? source.toLocalFile()
                       : source.scheme() == QLatin1String("qrc") ? QLatin1Char(':') + source.path()
                                                                 : source.toString();
  QImageReader reader(path);
  reader.setAutoTransform(true);
  return reader.read();
}

}  // namespace

QList<QColor> ColorQuantizer::quantize(const QImage& source, int depth) {
  if (source.isNull()) return {};
  const QImage image = source.convertToFormat(QImage::Format_ARGB32);
  Box all;
  all.pixels.reserve(static_cast<size_t>(image.width()) * image.height());
  for (int y = 0; y < image.height(); ++y) {
    const auto* line = reinterpret_cast<const QRgb*>(image.constScanLine(y));
    for (int x = 0; x < image.width(); ++x) {
      // Nearly transparent pixels carry no colour of the picture.
      if (qAlpha(line[x]) < 16) continue;
      all.pixels.push_back({qRed(line[x]), qGreen(line[x]), qBlue(line[x])});
    }
  }
  if (all.pixels.empty()) return {};

  std::vector<Box> boxes;
  boxes.push_back(std::move(all));
  for (int level = 0; level < std::clamp(depth, 0, 8); ++level) {
    std::vector<Box> next;
    next.reserve(boxes.size() * 2);
    for (Box& box : boxes) {
      if (box.pixels.size() < 2) {
        next.push_back(std::move(box));
        continue;
      }
      const int c = box.widestChannel();
      const auto mid = box.pixels.begin() + static_cast<std::ptrdiff_t>(box.pixels.size() / 2);
      std::nth_element(box.pixels.begin(), mid, box.pixels.end(),
                       [c](const Pixel& a, const Pixel& b) { return a[c] < b[c]; });
      Box upper;
      upper.pixels.assign(mid, box.pixels.end());
      box.pixels.erase(mid, box.pixels.end());
      next.push_back(std::move(box));
      next.push_back(std::move(upper));
    }
    boxes = std::move(next);
  }
  std::stable_sort(boxes.begin(), boxes.end(),
                   [](const Box& a, const Box& b) { return a.pixels.size() > b.pixels.size(); });
  QList<QColor> colors;
  colors.reserve(static_cast<qsizetype>(boxes.size()));
  for (const Box& box : boxes) {
    if (!box.pixels.empty()) colors.append(box.average());
  }
  return colors;
}

ColorQuantizer::ColorQuantizer(QObject* parent)
    : QObject(parent), generation_(std::make_shared<int>(0)) {}

ColorQuantizer::~ColorQuantizer() { ++*generation_; }

void ColorQuantizer::setSource(const QUrl& source) {
  if (source == source_) return;
  source_ = source;
  emit sourceChanged();
  schedule();
}

void ColorQuantizer::setDepth(qreal depth) {
  if (qFuzzyCompare(depth, depth_)) return;
  depth_ = depth;
  emit depthChanged();
  schedule();
}

void ColorQuantizer::setImageRect(const QRect& rect) {
  if (rect == imageRect_) return;
  imageRect_ = rect;
  emit imageRectChanged();
  schedule();
}

void ColorQuantizer::resetImageRect() { setImageRect(QRect()); }

void ColorQuantizer::setRescaleSize(qreal size) {
  if (qFuzzyCompare(size, rescaleSize_)) return;
  rescaleSize_ = size;
  emit rescaleSizeChanged();
  schedule();
}

void ColorQuantizer::componentComplete() {
  complete_ = true;
  schedule();
}

// Several properties set in one go start one run.
void ColorQuantizer::schedule() {
  if (!complete_ || pending_) return;
  pending_ = true;
  QTimer::singleShot(0, this, [this] {
    pending_ = false;
    run();
  });
}

void ColorQuantizer::run() {
  const int generation = ++*generation_;
  if (source_.isEmpty()) {
    if (!colors_.isEmpty()) {
      colors_.clear();
      emit colorsChanged();
    }
    return;
  }
  const QUrl source = source_;
  const QRect rect = imageRect_;
  const int size = static_cast<int>(rescaleSize_);
  const int depth = static_cast<int>(depth_);
  std::shared_ptr<int> current = generation_;
  QPointer<ColorQuantizer> self(this);
  QThreadPool::globalInstance()->start([source, rect, size, depth, self, current, generation] {
    QImage image = loadImage(source);
    if (!image.isNull() && rect.isValid()) image = image.copy(rect);
    if (!image.isNull() && size > 0)
      image = image.scaled(size, size, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
    QList<QColor> colors = quantize(image, depth);
    if (image.isNull()) qWarning("ColorQuantizer: cannot read %s", qPrintable(source.toString()));
    QMetaObject::invokeMethod(
        qApp,
        [self, current, generation, colors = std::move(colors)] {
          if (!self || *current != generation) return;
          self->colors_ = colors;
          emit self->colorsChanged();
        },
        Qt::QueuedConnection);
  });
}

}  // namespace waku::quickshell_io
