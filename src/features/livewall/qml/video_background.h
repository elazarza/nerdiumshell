#pragma once

#include <QtQml/qqmlregistration.h>

#include <QQuickItem>
#include <QTimer>
#include <memory>

#include "features/livewall/video_engine.h"

class QSGTexture;

namespace waku::livewall {

// A looping, muted video that fills the item without distortion (cropping the overflow, like a
// wallpaper's "fill"), for live wallpapers:
//
//     VideoBackground { anchors.fill: parent; source: "C:/clips/rain.mp4"; playing: !paused }
//
// Decoded by Windows on the graphics card (Media Foundation, video_engine.h) into a texture on
// the same Direct3D 11 device the window renders with, so a frame is never copied to the CPU.
// `playing` false pauses decoding and drawing; `maxFps` caps how often a new frame is drawn (the
// CPU cost: WallRotate's video_max_fps). `failed` is set when the file cannot be played; nothing
// is drawn then. Needs the Direct3D 11 backend (Qt Quick's default on Windows); with any other it
// draws nothing.
//
// Threads: properties on the GUI thread; the engine lives on the render thread.
class VideoBackground : public QQuickItem {
  Q_OBJECT
  QML_ELEMENT
  Q_PROPERTY(QString source READ source WRITE setSource NOTIFY sourceChanged FINAL)
  Q_PROPERTY(bool playing READ playing WRITE setPlaying NOTIFY playingChanged FINAL)
  Q_PROPERTY(int maxFps READ maxFps WRITE setMaxFps NOTIFY maxFpsChanged FINAL)
  Q_PROPERTY(bool failed READ failed NOTIFY failedChanged FINAL)

 public:
  explicit VideoBackground(QQuickItem* parent = nullptr);
  ~VideoBackground() override;

  QString source() const { return source_; }
  void setSource(const QString& source);
  bool playing() const { return playing_; }
  void setPlaying(bool playing);
  int maxFps() const { return maxFps_; }
  void setMaxFps(int fps);
  bool failed() const { return failed_; }

 signals:
  void sourceChanged();
  void playingChanged();
  void maxFpsChanged();
  void failedChanged();

 protected:
  QSGNode* updatePaintNode(QSGNode* old, UpdatePaintNodeData*) override;
  void releaseResources() override;
  void itemChange(ItemChange change, const ItemChangeData& value) override;

 private:
  void updateTimer();
  void setFailed(bool failed);

  QString source_;
  bool playing_ = true;
  int maxFps_ = 60;
  bool failed_ = false;
  bool reopen_ = true;  // the source changed: the render thread opens it again
  QTimer tick_;

  // Render thread.
  std::unique_ptr<VideoEngine> engine_;
  QSGTexture* texture_ = nullptr;
  void* wrapped_ = nullptr;  // the native texture texture_ wraps
};

}  // namespace waku::livewall
