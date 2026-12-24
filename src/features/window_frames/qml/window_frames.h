#pragma once

#include <QtQml/qqmlregistration.h>

#include <QColor>
#include <QObject>
#include <QTimer>
#include <memory>
#include <set>

#include "features/window_frames/frame_painter.h"

namespace waku::window_frames {

// The borders and title bars of other programs' windows, in colours of your choice:
//
//     WindowFrames { enabled: true; activeBorder: Theme.accent; border: "#333"; caption: "#111" }
//
// `activeBorder` is the window in front, `border` every other one; `caption` and `captionText` are
// the title bar. A colour that is not set stays Windows' own. Programs that draw their own title
// bar (browsers, most Electron apps) show only the border. New windows are painted as they appear.
//
// While `enabled` is false, and when the object goes away, every painted window gets Windows' own
// colours back. Needs Windows 11; does nothing without a live desktop. GUI thread only.
class WindowFrames : public QObject {
  Q_OBJECT
  QML_ELEMENT
  Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY changed FINAL)
  Q_PROPERTY(QColor activeBorder READ activeBorder WRITE setActiveBorder NOTIFY changed FINAL)
  Q_PROPERTY(QColor border READ border WRITE setBorder NOTIFY changed FINAL)
  Q_PROPERTY(QColor caption READ caption WRITE setCaption NOTIFY changed FINAL)
  Q_PROPERTY(QColor captionText READ captionText WRITE setCaptionText NOTIFY changed FINAL)

 public:
  explicit WindowFrames(QObject* parent = nullptr);
  // Test seam: a fake painter; null means none.
  WindowFrames(std::unique_ptr<FramePainter> painter, QObject* parent);
  ~WindowFrames() override;

  bool enabled() const { return enabled_; }
  void setEnabled(bool enabled);
  QColor activeBorder() const { return activeBorder_; }
  void setActiveBorder(const QColor& color) { setColor(activeBorder_, color); }
  QColor border() const { return border_; }
  void setBorder(const QColor& color) { setColor(border_, color); }
  QColor caption() const { return caption_; }
  void setCaption(const QColor& color) { setColor(caption_, color); }
  QColor captionText() const { return captionText_; }
  void setCaptionText(const QColor& color) { setColor(captionText_, color); }

 signals:
  void changed();

 private:
  using WindowId = FramePainter::WindowId;

  void setColor(QColor& target, const QColor& color);
  void apply();
  void paint(WindowId window);
  void activated(WindowId window);
  void restore();

  std::unique_ptr<FramePainter> painter_;
  // Several properties change together with a theme: one pass over the windows for all of them.
  QTimer pending_;
  std::set<WindowId> painted_;
  WindowId front_ = 0;
  bool enabled_ = false;
  bool watching_ = false;
  QColor activeBorder_;
  QColor border_;
  QColor caption_;
  QColor captionText_;
};

}  // namespace waku::window_frames
