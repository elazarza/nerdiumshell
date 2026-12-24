#pragma once

#include <map>
#include <set>
#include <utility>

#include "features/window_frames/frame_painter.h"

namespace waku::window_frames {

// What a FakeFramePainter shows and records; outlives the painter.
struct FakeFrames {
  std::set<FramePainter::WindowId> open;
  FramePainter::WindowId front = 0;
  std::map<FramePainter::WindowId, FrameColors> painted;
  int paints = 0;
  std::function<void(FramePainter::WindowId)> appeared;
  std::function<void(FramePainter::WindowId)> activated;
};

class FakeFramePainter final : public FramePainter {
 public:
  explicit FakeFramePainter(FakeFrames& frames) : frames_(frames) {}

  std::vector<WindowId> windows() override { return {frames_.open.begin(), frames_.open.end()}; }
  bool hasFrame(WindowId window) override { return frames_.open.contains(window); }
  WindowId foreground() override { return frames_.front; }
  void paint(WindowId window, const FrameColors& colors) override {
    ++frames_.paints;
    frames_.painted[window] = colors;
  }
  void watch(std::function<void(WindowId)> appeared,
             std::function<void(WindowId)> activated) override {
    frames_.appeared = std::move(appeared);
    frames_.activated = std::move(activated);
  }
  void stop() override {
    frames_.appeared = nullptr;
    frames_.activated = nullptr;
  }

 private:
  FakeFrames& frames_;
};

}  // namespace waku::window_frames
