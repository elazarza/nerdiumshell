#pragma once

#include <QImage>
#include <QSize>
#include <QString>
#include <QVector3D>
#include <deque>
#include <memory>
#include <vector>

#include "features/cyberspace/city.h"

namespace waku::cyberspace {

// What the renderer draws, made on the GUI thread from a City: boxes (towers and drawers), drawn
// instanced, and labels (names from the label atlas on flat quads).

struct BoxInstance {
  float centre[3];
  float half[3];
  float colour[4];  // rgb, and the glow (1: normal, more when pointed at or chosen)
  float misc[2];    // kind (0 tower, 1 drawer), a random number per box
};

struct LabelInstance {
  float centre[3];
  float right[3];  // half the quad's width, along the text
  float up[3];     // half its height
  float uv[4];     // left, top, right, bottom in the atlas
  float colour[4];
};

struct Geometry {
  quint64 revision = 0;  // changes with the content, so the renderer uploads it once
  std::vector<BoxInstance> boxes;
  std::vector<LabelInstance> labels;
};

struct Palette {
  QVector3D accent{0.2F, 0.9F, 1.0F};
  QVector3D accent2{1.0F, 0.3F, 0.8F};
  QVector3D background{0.01F, 0.02F, 0.05F};
};

// What is pointed at and chosen.
struct Look {
  int hoverTower = -1;
  int hoverDrawer = -1;
  int selectedDrawer = -1;
  int targetTower = -1;
};

// A piece of the label atlas to upload (8 bits a pixel: the text's coverage).
struct AtlasUpdate {
  int x = 0;
  int y = 0;
  QImage image;
};

struct LabelRef {
  bool valid = false;
  float uv[4] = {0, 0, 0, 0};
  float aspect = 1;  // width over height
};

// The names in the scene, drawn into one texture. A fixed number of slots: one per tower for its
// name, and the drawers of two towers at a time (the ones the camera is nearest to), so the
// texture's size does not grow with the folder. Drawing a name takes time, so they are queued and
// work() draws a few per frame.
class LabelAtlas {
 public:
  static constexpr int kWidth = 2048;
  static constexpr int kHeight = 4096;
  static constexpr int kSlotWidth = 512;
  static constexpr int kSlotHeight = 32;
  static constexpr int kTowerSlots = 72;
  static constexpr int kSetSize = 200;
  static constexpr int kSets = 2;

  LabelAtlas();

  // A new city: every slot is free again and its towers' names are queued.
  void reset(const City& city);
  // Gives the drawers of `tower` labels, in place of the set used longest ago. Nothing when it
  // has them already.
  void want(const City& city, int tower);
  bool has(int tower) const;
  // Draws up to `budget` queued names; the changed pieces are appended to `updates`. True when
  // any was drawn (the geometry then needs building again).
  bool work(int budget, std::vector<AtlasUpdate>* updates);
  bool idle() const { return queue_.empty(); }

  LabelRef towerLabel(int tower) const;
  LabelRef drawerLabel(const City& city, int drawer) const;
  // The whole atlas, for a renderer that starts empty.
  const QImage& image() const { return image_; }

 private:
  struct Job {
    int slot;
    QString text;
    int maxWidth;
  };
  LabelRef ref(int slot) const;

  QImage image_;
  std::vector<int> widths_;  // per slot, in pixels; 0: nothing drawn
  std::deque<Job> queue_;
  int setTower_[kSets] = {-1, -1};
  int nextSet_ = 0;
};

Geometry buildGeometry(const City& city, const Palette& palette, const Look& look,
                       const LabelAtlas& labels);

// One frame's input.
struct Frame {
  QSize size;  // of the picture, in pixels
  float viewProjection[16];
  float inverseViewProjection[16];
  float eye[3];
  float time = 0;  // seconds, for the motion in the lights
  float fade = 0;  // 0: the scene, 1: dark (between two cities)
  float cityRadius = 100;
  Palette palette;
  std::shared_ptr<const Geometry> geometry;
  std::vector<AtlasUpdate> atlas;
};

// Draws frames into a texture of its own on the Direct3D 11 device the window renders with
// (win32/scene_renderer_win.cpp), with its own depth buffer: the window has none
// (QSG_NO_DEPTH_BUFFER). The window's own drawing state is left as it was.
//
// Threads: every call on the thread that renders with the device.
class SceneRenderer {
 public:
  virtual ~SceneRenderer() = default;
  // False when the device cannot be used (the shaders do not compile, no deferred context).
  virtual bool init(void* d3d11Device) = 0;
  // Draws the frame and returns the picture (an ID3D11Texture2D*), null on failure.
  virtual void* render(const Frame& frame) = 0;
  virtual QSize size() const = 0;
};

std::unique_ptr<SceneRenderer> makeWin32SceneRenderer();

}  // namespace waku::cyberspace
