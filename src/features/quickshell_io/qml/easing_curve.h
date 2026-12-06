#pragma once

#include <QtQml/qqmlregistration.h>

#include <QEasingCurve>
#include <QObject>
#include <QPointF>
#include <QRectF>

namespace waku::quickshell_io {

// Quickshell's EasingCurve: an easing curve to evaluate from QML, set up like
// PropertyAnimation.easing (`curve.type: Easing.OutCubic`, `curve.amplitude`, ...).
//
//     EasingCurve { id: ease; curve.type: Easing.InOutQuad }
//     x: ease.interpolate(progress, 0, 200)
class EasingCurve : public QObject {
  Q_OBJECT
  QML_ELEMENT
  Q_PROPERTY(QEasingCurve curve READ curve WRITE setCurve NOTIFY curveChanged FINAL)

 public:
  explicit EasingCurve(QObject* parent = nullptr) : QObject(parent) {}

  QEasingCurve curve() const { return curve_; }
  void setCurve(const QEasingCurve& curve);

  // The curve's Y for an X from 0 to 1.
  Q_INVOKABLE qreal valueAt(qreal x) const;
  // Between two numbers, points or rects, by the curve's Y at x.
  Q_INVOKABLE qreal interpolate(qreal x, qreal a, qreal b) const;
  Q_INVOKABLE QPointF interpolate(qreal x, const QPointF& a, const QPointF& b) const;
  Q_INVOKABLE QRectF interpolate(qreal x, const QRectF& a, const QRectF& b) const;

 signals:
  void curveChanged();

 private:
  QEasingCurve curve_;
};

}  // namespace waku::quickshell_io
