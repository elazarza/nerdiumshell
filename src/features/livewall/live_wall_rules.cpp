#include "features/livewall/live_wall_rules.h"

#include <QFileInfo>
#include <QStringList>

namespace waku::livewall {

QString mediaKind(const QString& path) {
  const QString ext = QFileInfo(path).suffix().toLower();
  if (ext == QLatin1String("gif")) return QStringLiteral("gif");
  static const QStringList videos{QStringLiteral("mp4"), QStringLiteral("m4v"), QStringLiteral("mov"),
                                  QStringLiteral("wmv"), QStringLiteral("avi"), QStringLiteral("mkv"),
                                  QStringLiteral("webm")};
  if (videos.contains(ext)) return QStringLiteral("video");
  static const QStringList images{QStringLiteral("jpg"), QStringLiteral("jpeg"), QStringLiteral("png"),
                                  QStringLiteral("bmp"), QStringLiteral("webp")};
  if (images.contains(ext)) return QStringLiteral("image");
  return {};
}

bool coversArea(const QRect& window, const QRect& workArea) {
  if (!window.isValid() || !workArea.isValid()) return false;
  return window.left() <= workArea.left() && window.top() <= workArea.top() &&
         window.right() >= workArea.right() && window.bottom() >= workArea.bottom();
}

bool shouldPause(const PauseInputs& in) {
  if (in.locked || in.displayOff || in.busy) return true;
  if (in.onBattery && in.pauseOnBattery) return true;
  return in.covered && in.pauseWhenCovered;
}

QRectF coverSourceRect(const QSizeF& source, const QSizeF& target) {
  if (source.width() <= 0 || source.height() <= 0 || target.width() <= 0 || target.height() <= 0)
    return QRectF(QPointF(0, 0), source);
  const qreal scale = std::max(target.width() / source.width(), target.height() / source.height());
  const qreal w = target.width() / scale;
  const qreal h = target.height() / scale;
  return QRectF((source.width() - w) / 2, (source.height() - h) / 2, w, h);
}

}  // namespace waku::livewall
