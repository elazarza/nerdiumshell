#include "features/livewall/qml/video_background.h"

#include <QtQuick/qsgtexture_platform.h>

#include <QQuickWindow>
#include <QRunnable>
#include <QSGRendererInterface>
#include <QSGSimpleTextureNode>
#include <QSGTexture>
#include <QUrl>
#include <algorithm>

#include "features/livewall/live_wall_rules.h"

namespace waku::livewall {
namespace {

// Deletes the engine and its texture wrapper on the render thread, where they were made.
class Cleanup final : public QRunnable {
 public:
  Cleanup(std::unique_ptr<VideoEngine> engine, QSGTexture* texture)
      : engine_(std::move(engine)), texture_(texture) {}
  void run() override {
    delete texture_;
    engine_.reset();
  }

 private:
  std::unique_ptr<VideoEngine> engine_;
  QSGTexture* texture_;
};

}  // namespace

VideoBackground::VideoBackground(QQuickItem* parent) : QQuickItem(parent) {
  setFlag(ItemHasContents, true);
  // Each tick asks for a frame; the engine says whether a new one is due.
  connect(&tick_, &QTimer::timeout, this, &QQuickItem::update);
  tick_.setTimerType(Qt::PreciseTimer);
}

VideoBackground::~VideoBackground() {
  delete texture_;
  texture_ = nullptr;
  engine_.reset();
}

void VideoBackground::setSource(const QString& source) {
  QString path = source;
  if (path.startsWith(QLatin1String("file:"))) path = QUrl(path).toLocalFile();
  if (path == source_) return;
  source_ = path;
  reopen_ = true;
  setFailed(false);
  emit sourceChanged();
  updateTimer();
  update();
}

void VideoBackground::setPlaying(bool playing) {
  if (playing == playing_) return;
  playing_ = playing;
  emit playingChanged();
  updateTimer();
  update();
}

void VideoBackground::setMaxFps(int fps) {
  fps = std::clamp(fps, 1, 240);
  if (fps == maxFps_) return;
  maxFps_ = fps;
  emit maxFpsChanged();
  updateTimer();
}

void VideoBackground::setFailed(bool failed) {
  if (failed == failed_) return;
  failed_ = failed;
  emit failedChanged();
}

void VideoBackground::updateTimer() {
  const bool run = playing_ && !source_.isEmpty() && !failed_ && isVisible() && window();
  if (run) {
    tick_.setInterval(1000 / maxFps_);
    if (!tick_.isActive()) tick_.start();
  } else {
    tick_.stop();
  }
}

void VideoBackground::itemChange(ItemChange change, const ItemChangeData& value) {
  if (change == ItemSceneChange || change == ItemVisibleHasChanged) updateTimer();
  QQuickItem::itemChange(change, value);
}

void VideoBackground::releaseResources() {
  tick_.stop();
  if (window() && (engine_ || texture_)) {
    window()->scheduleRenderJob(new Cleanup(std::move(engine_), texture_), QQuickWindow::NoStage);
    texture_ = nullptr;
    wrapped_ = nullptr;
  }
}

QSGNode* VideoBackground::updatePaintNode(QSGNode* old, UpdatePaintNodeData*) {
  QQuickWindow* win = window();
  if (!win || win->rendererInterface()->graphicsApi() != QSGRendererInterface::Direct3D11) {
    delete old;
    return nullptr;
  }
  if (reopen_) {
    reopen_ = false;
    delete texture_;
    texture_ = nullptr;
    wrapped_ = nullptr;
    engine_.reset();
    if (!source_.isEmpty()) {
      void* device =
          win->rendererInterface()->getResource(win, QSGRendererInterface::DeviceResource);
      engine_ = makeWin32VideoEngine();
      if (!engine_->open(device, source_)) {
        engine_.reset();
        QMetaObject::invokeMethod(
            this,
            [this] {
              setFailed(true);
              updateTimer();
            },
            Qt::QueuedConnection);
      }
    }
  }
  if (!engine_) {
    delete old;
    return nullptr;
  }
  engine_->setPlaying(playing_);
  if (engine_->failed()) {
    QMetaObject::invokeMethod(
        this,
        [this] {
          setFailed(true);
          updateTimer();
        },
        Qt::QueuedConnection);
  }
  bool fresh = false;
  void* native = engine_->frame(&fresh);
  if (!native) {
    delete old;
    return nullptr;
  }
  if (native != wrapped_ || !texture_) {
    delete texture_;
    texture_ = QNativeInterface::QSGD3D11Texture::fromNative(native, win, engine_->size());
    wrapped_ = native;
  }
  auto* node = static_cast<QSGSimpleTextureNode*>(old);
  if (!node) node = new QSGSimpleTextureNode;
  node->setTexture(texture_);
  node->setFiltering(QSGTexture::Linear);
  node->setRect(boundingRect());
  node->setSourceRect(coverSourceRect(QSizeF(engine_->size()), boundingRect().size()));
  if (fresh) node->markDirty(QSGNode::DirtyMaterial);
  return node;
}

}  // namespace waku::livewall
