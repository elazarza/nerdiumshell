#include "features/quickshell_io/qml/easing_curve.h"

namespace waku::quickshell_io {

void EasingCurve::setCurve(const QEasingCurve& curve) {
  if (curve == curve_) return;
  curve_ = curve;
  emit curveChanged();
}

qreal EasingCurve::valueAt(qreal x) const { return curve_.valueForProgress(x); }

qreal EasingCurve::interpolate(qreal x, qreal a, qreal b) const { return a + (b - a) * valueAt(x); }

QPointF EasingCurve::interpolate(qreal x, const QPointF& a, const QPointF& b) const {
  const qreal y = valueAt(x);
  return {a.x() + (b.x() - a.x()) * y, a.y() + (b.y() - a.y()) * y};
}

QRectF EasingCurve::interpolate(qreal x, const QRectF& a, const QRectF& b) const {
  const qreal y = valueAt(x);
  return {a.x() + (b.x() - a.x()) * y, a.y() + (b.y() - a.y()) * y,
          a.width() + (b.width() - a.width()) * y, a.height() + (b.height() - a.height()) * y};
}

}  // namespace waku::quickshell_io
