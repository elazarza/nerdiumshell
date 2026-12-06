// Quickshell's EasingCurve and ColorQuantizer.
#include <gtest/gtest.h>

#include <QColor>
#include <QImage>
#include <QPainter>
#include <QQmlComponent>
#include <QQmlEngine>
#include <QTemporaryDir>
#include <QTest>
#include <memory>

#include "features/quickshell_io/qml/color_quantizer.h"
#include "features/quickshell_io/qml/easing_curve.h"

using namespace waku::quickshell_io;

TEST(QuickshellEasingCurve, EvaluatesAndInterpolatesFromQml) {
  QQmlEngine engine;
  QQmlComponent component(&engine);
  component.setData(R"(
import QtQuick
import Quickshell
Item {
    EasingCurve { id: linear }
    EasingCurve { id: quad; curve.type: Easing.InQuad }
    property real linearHalf: linear.valueAt(0.5)
    property real quadHalf: quad.valueAt(0.5)
    property real number: quad.interpolate(0.5, 100, 200)
    property point pt: linear.interpolate(0.25, Qt.point(0, 0), Qt.point(40, 80))
    property rect r: linear.interpolate(0.5, Qt.rect(0, 0, 10, 10), Qt.rect(10, 20, 30, 50))
}
)",
                    QUrl(QStringLiteral("file:///easing.qml")));
  ASSERT_FALSE(component.isError()) << qPrintable(component.errorString());
  std::unique_ptr<QObject> root(component.create());
  ASSERT_NE(root, nullptr);
  EXPECT_DOUBLE_EQ(root->property("linearHalf").toDouble(), 0.5);
  EXPECT_DOUBLE_EQ(root->property("quadHalf").toDouble(), 0.25);
  EXPECT_DOUBLE_EQ(root->property("number").toDouble(), 125.0);
  EXPECT_EQ(root->property("pt").toPointF(), QPointF(10, 20));
  EXPECT_EQ(root->property("r").toRectF(), QRectF(5, 10, 20, 30));
}

TEST(QuickshellColorQuantizer, SplitsAnImageIntoItsColours) {
  // Three quarters red, one quarter blue. The median split puts half the pixels in each box: red
  // alone, and the blue with the reddest of the rest.
  QImage image(40, 40, QImage::Format_ARGB32);
  image.fill(QColor(255, 0, 0));
  QPainter(&image).fillRect(0, 0, 40, 10, QColor(0, 0, 255));
  const QList<QColor> two = ColorQuantizer::quantize(image, 1);
  ASSERT_EQ(two.size(), 2);
  EXPECT_TRUE(two.contains(QColor(255, 0, 0)));
  EXPECT_TRUE(two.contains(QColor(127, 0, 127)));

  const QList<QColor> one = ColorQuantizer::quantize(image, 0);
  ASSERT_EQ(one.size(), 1);
  EXPECT_EQ(one[0].red(), 191);
  EXPECT_EQ(one[0].blue(), 63);

  EXPECT_TRUE(ColorQuantizer::quantize(QImage(), 3).isEmpty());
}

TEST(QuickshellColorQuantizer, ReadsTheSourceFromQml) {
  QTemporaryDir dir;
  ASSERT_TRUE(dir.isValid());
  const QString file = dir.filePath(QStringLiteral("wall.png"));
  QImage image(16, 16, QImage::Format_ARGB32);
  image.fill(QColor(10, 200, 30));
  ASSERT_TRUE(image.save(file));

  QQmlEngine engine;
  QQmlComponent component(&engine);
  component.setData(QStringLiteral(R"(
import QtQuick
import Quickshell
ColorQuantizer { source: "%1"; depth: 2; rescaleSize: 8 }
)")
                        .arg(QUrl::fromLocalFile(file).toString())
                        .toUtf8(),
                    QUrl(QStringLiteral("file:///quant.qml")));
  ASSERT_FALSE(component.isError()) << qPrintable(component.errorString());
  std::unique_ptr<QObject> root(component.create());
  ASSERT_NE(root, nullptr);
  auto* quantizer = qobject_cast<ColorQuantizer*>(root.get());
  ASSERT_NE(quantizer, nullptr);
  ASSERT_TRUE(QTest::qWaitFor([&] { return !quantizer->colors().isEmpty(); }, 10000));
  EXPECT_EQ(quantizer->colors().size(), 4);
  EXPECT_EQ(quantizer->colors().first(), QColor(10, 200, 30));
}
