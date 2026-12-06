#pragma once

#include <QtQml/qqmlregistration.h>

#include <QObject>
#include <QPointer>

#include "host/qml/region.h"
#include "host/qml/window_enums.h"

namespace waku::host {

class QsWindow;

// Quickshell.Wayland's BackgroundEffect, an attached object of a shell window:
//
//     PanelWindow { color: "#80000000"; BackgroundEffect.blurRegion: Region { item: content } }
//
// On Windows the compositor blurs behind a whole window, not a region: a non-null `blurRegion`
// sets the window's backdrop to Backdrop.Blur, null puts back the backdrop it had before. The
// region's shape is kept for the shell to read but not applied.
class BackgroundEffect : public QObject {
  Q_OBJECT
  QML_ELEMENT
  QML_UNCREATABLE("BackgroundEffect is an attached property of a shell window")
  QML_ATTACHED(waku::host::BackgroundEffect)
  Q_PROPERTY(waku::host::Region* blurRegion READ blurRegion WRITE setBlurRegion NOTIFY
                 blurRegionChanged FINAL)

 public:
  explicit BackgroundEffect(QObject* attachee = nullptr);
  static BackgroundEffect* qmlAttachedProperties(QObject* object) {
    return new BackgroundEffect(object);
  }

  Region* blurRegion() const { return region_; }
  void setBlurRegion(Region* region);

 signals:
  void blurRegionChanged();

 private:
  QPointer<QsWindow> window_;
  QPointer<Region> region_;
  Backdrop::Kind previous_ = Backdrop::None;
  bool applied_ = false;
};

}  // namespace waku::host
