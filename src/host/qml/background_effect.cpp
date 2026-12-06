#include "host/qml/background_effect.h"

#include "host/qml/qs_window.h"

namespace waku::host {

BackgroundEffect::BackgroundEffect(QObject* attachee)
    : QObject(attachee), window_(qobject_cast<QsWindow*>(attachee)) {}

void BackgroundEffect::setBlurRegion(Region* region) {
  if (region == region_) return;
  region_ = region;
  emit blurRegionChanged();
  if (!window_) return;
  if (region_ && !applied_) {
    previous_ = window_->backdrop();
    applied_ = true;
    window_->setBackdrop(Backdrop::Blur);
  } else if (!region_ && applied_) {
    applied_ = false;
    window_->setBackdrop(previous_);
  }
}

}  // namespace waku::host
