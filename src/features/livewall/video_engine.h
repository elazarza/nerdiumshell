#pragma once

#include <QSize>
#include <QString>
#include <memory>

namespace waku::livewall {

// A looping, muted video, decoded by Windows (Media Foundation's Media Engine, hardware decoding)
// into a Direct3D 11 texture on the device the caller renders with, as
// github.com/elazarza/wallrotate plays its video backgrounds. Nothing is cached in memory.
//
// Threads: every call on the thread that renders with the device (the scene graph's render
// thread); open() joins it to COM and starts Media Foundation once.
class VideoEngine {
 public:
  virtual ~VideoEngine() = default;
  // Opens `path` on `d3d11Device` (an ID3D11Device*) and starts playing it; false when it cannot.
  virtual bool open(void* d3d11Device, const QString& path) = 0;
  virtual void setPlaying(bool playing) = 0;
  // The video's own size; empty until the first frame is known.
  virtual QSize size() const = 0;
  // The frame due now, copied into the engine's own texture (an ID3D11Texture2D*): null before
  // the first frame. `fresh` is set when the texture holds a new frame since the last call.
  virtual void* frame(bool* fresh) = 0;
  // A decoding error (an unsupported file, a missing codec); the item then shows nothing.
  virtual bool failed() const = 0;
};

std::unique_ptr<VideoEngine> makeWin32VideoEngine();

}  // namespace waku::livewall
