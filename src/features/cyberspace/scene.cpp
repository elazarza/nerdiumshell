#include "features/cyberspace/scene.h"

#include <QFont>
#include <QFontMetrics>
#include <QPainter>
#include <algorithm>
#include <cmath>

namespace waku::cyberspace {
namespace {

constexpr int kColumns = LabelAtlas::kWidth / LabelAtlas::kSlotWidth;
constexpr int kTowerNameWidth = LabelAtlas::kSlotWidth - 8;
constexpr int kDrawerNameWidth = 360;

QVector3D kindColour(FileKind kind, const Palette& palette) {
  switch (kind) {
    case FileKind::Document:
      return {0.35F, 0.8F, 1.0F};
    case FileKind::Image:
      return {1.0F, 0.35F, 0.8F};
    case FileKind::Audio:
      return {0.6F, 0.45F, 1.0F};
    case FileKind::Video:
      return {1.0F, 0.55F, 0.2F};
    case FileKind::Code:
      return {0.3F, 1.0F, 0.55F};
    case FileKind::Archive:
      return {1.0F, 0.85F, 0.3F};
    case FileKind::Program:
      return {1.0F, 0.3F, 0.3F};
    case FileKind::Folder:
      return {1.0F, 1.0F, 1.0F};
    case FileKind::Other:
      break;
  }
  return palette.accent;
}

void put(float* out, const QVector3D& v) {
  out[0] = v.x();
  out[1] = v.y();
  out[2] = v.z();
}

// A number from 0 to 1 that depends only on `n`.
float noise(int n) {
  quint32 x = static_cast<quint32>(n) * 747796405U + 2891336453U;
  x = ((x >> ((x >> 28U) + 4U)) ^ x) * 277803737U;
  x = (x >> 22U) ^ x;
  return static_cast<float>(x & 0xFFFFU) / 65535.0F;
}

// A label that fits in `maxHalfWidth` and is at most `maxHalfHeight` tall.
void addLabel(Geometry& out, const LabelRef& ref, const QVector3D& centre, const QVector3D& normal,
              float maxHalfWidth, float maxHalfHeight, const QVector3D& colour, float alpha) {
  if (!ref.valid) return;
  float halfHeight = maxHalfHeight;
  float halfWidth = halfHeight * ref.aspect;
  if (halfWidth > maxHalfWidth) {
    halfHeight *= maxHalfWidth / halfWidth;
    halfWidth = maxHalfWidth;
  }
  LabelInstance label;
  put(label.centre, centre);
  put(label.right, QVector3D::crossProduct(QVector3D(0, 1, 0), normal) * halfWidth);
  put(label.up, QVector3D(0, halfHeight, 0));
  std::copy(std::begin(ref.uv), std::end(ref.uv), label.uv);
  put(label.colour, colour);
  label.colour[3] = alpha;
  out.labels.push_back(label);
}

}  // namespace

LabelAtlas::LabelAtlas()
    : image_(kWidth, kHeight, QImage::Format_Grayscale8),
      widths_(static_cast<size_t>(kTowerSlots + kSets * kSetSize), 0) {
  image_.fill(0);
}

void LabelAtlas::reset(const City& city) {
  std::fill(widths_.begin(), widths_.end(), 0);
  queue_.clear();
  for (int& tower : setTower_) tower = -1;
  nextSet_ = 0;
  const int towers = std::min(static_cast<int>(city.towers.size()), kTowerSlots);
  for (int i = 0; i < towers; ++i) {
    const Tower& tower = city.towers[static_cast<size_t>(i)];
    QString text = tower.name;
    if (tower.more > 0) text += QStringLiteral("  +%1").arg(tower.more);
    queue_.push_back({i, text, kTowerNameWidth});
  }
}

bool LabelAtlas::has(int tower) const {
  return std::find(std::begin(setTower_), std::end(setTower_), tower) != std::end(setTower_);
}

void LabelAtlas::want(const City& city, int tower) {
  if (tower < 0 || tower >= static_cast<int>(city.towers.size()) || has(tower)) return;
  const Tower& t = city.towers[static_cast<size_t>(tower)];
  if (t.drawerCount == 0) return;
  const int set = nextSet_;
  nextSet_ = (nextSet_ + 1) % kSets;
  const int first = kTowerSlots + set * kSetSize;
  // The set's old names go, drawn or still queued.
  std::fill(widths_.begin() + first, widths_.begin() + first + kSetSize, 0);
  std::erase_if(
      queue_, [first](const Job& job) { return job.slot >= first && job.slot < first + kSetSize; });
  setTower_[set] = tower;
  const int count = std::min(t.drawerCount, kSetSize);
  for (int i = 0; i < count; ++i) {
    queue_.push_back(
        {first + i, city.drawers[static_cast<size_t>(t.firstDrawer + i)].name, kDrawerNameWidth});
  }
}

bool LabelAtlas::work(int budget, std::vector<AtlasUpdate>* updates) {
  if (queue_.empty() || budget <= 0) return false;
  QFont font(QStringLiteral("Cascadia Mono"));
  font.setStyleHint(QFont::Monospace);
  font.setPixelSize(22);
  font.setBold(true);
  const QFontMetrics metrics(font);
  QPainter painter(&image_);
  painter.setFont(font);
  painter.setRenderHint(QPainter::TextAntialiasing, true);
  bool drew = false;
  while (!queue_.empty() && budget-- > 0) {
    const Job job = queue_.front();
    queue_.pop_front();
    const QRect slot((job.slot % kColumns) * kSlotWidth, (job.slot / kColumns) * kSlotHeight,
                     kSlotWidth, kSlotHeight);
    const QString text = metrics.elidedText(job.text, Qt::ElideMiddle, job.maxWidth);
    const int width = std::clamp(metrics.horizontalAdvance(text) + 8, 8, kSlotWidth);
    painter.fillRect(slot, Qt::black);
    painter.setPen(Qt::white);
    painter.drawText(slot.adjusted(4, 0, 0, 0), Qt::AlignLeft | Qt::AlignVCenter, text);
    widths_[static_cast<size_t>(job.slot)] = width;
    if (updates) updates->push_back({slot.x(), slot.y(), image_.copy(slot)});
    drew = true;
  }
  return drew;
}

LabelRef LabelAtlas::ref(int slot) const {
  LabelRef out;
  const int width = widths_[static_cast<size_t>(slot)];
  if (width <= 0) return out;
  const float x = static_cast<float>((slot % kColumns) * kSlotWidth);
  const float y = static_cast<float>((slot / kColumns) * kSlotHeight);
  out.valid = true;
  out.uv[0] = (x + 0.5F) / kWidth;
  out.uv[1] = (y + 0.5F) / kHeight;
  out.uv[2] = (x + static_cast<float>(width) - 0.5F) / kWidth;
  out.uv[3] = (y + kSlotHeight - 0.5F) / kHeight;
  out.aspect = static_cast<float>(width) / kSlotHeight;
  return out;
}

LabelRef LabelAtlas::towerLabel(int tower) const {
  if (tower < 0 || tower >= kTowerSlots) return {};
  return ref(tower);
}

LabelRef LabelAtlas::drawerLabel(const City& city, int drawer) const {
  if (drawer < 0 || drawer >= static_cast<int>(city.drawers.size())) return {};
  const int tower = city.drawers[static_cast<size_t>(drawer)].tower;
  for (int set = 0; set < kSets; ++set) {
    if (setTower_[set] != tower) continue;
    const int index = drawer - city.towers[static_cast<size_t>(tower)].firstDrawer;
    if (index < 0 || index >= kSetSize) return {};
    return ref(kTowerSlots + set * kSetSize + index);
  }
  return {};
}

Geometry buildGeometry(const City& city, const Palette& palette, const Look& look,
                       const LabelAtlas& labels) {
  Geometry out;
  out.boxes.reserve(city.towers.size() + city.drawers.size());
  static const QVector3D normals[4] = {{0, 0, 1}, {1, 0, 0}, {0, 0, -1}, {-1, 0, 0}};
  const QVector3D white(1, 1, 1);

  for (size_t i = 0; i < city.towers.size(); ++i) {
    const Tower& tower = city.towers[i];
    const int index = static_cast<int>(i);
    BoxInstance box;
    put(box.centre, tower.box.centre);
    put(box.half, tower.box.half);
    put(box.colour, tower.core ? palette.accent2 : palette.accent);
    box.colour[3] =
        1.0F + (look.hoverTower == index ? 1.0F : 0.0F) + (look.targetTower == index ? 0.6F : 0.0F);
    box.misc[0] = 0;
    box.misc[1] = noise(index);
    out.boxes.push_back(box);

    const LabelRef name = labels.towerLabel(index);
    const float top = tower.box.centre.y() + tower.box.half.y();
    for (const QVector3D& n : normals) {
      const QVector3D centre = QVector3D(tower.box.centre.x(), top - 1.5F, tower.box.centre.z()) +
                               n * (tower.box.half.x() + 0.06F);
      addLabel(out, name, centre, n, tower.box.half.x() * 0.9F, 0.9F,
               white * 0.75F + (tower.core ? palette.accent2 : palette.accent) * 0.25F, 1.0F);
    }
  }

  for (size_t i = 0; i < city.drawers.size(); ++i) {
    const Drawer& drawer = city.drawers[i];
    const int index = static_cast<int>(i);
    const bool selected = look.selectedDrawer == index;
    const QVector3D centre = drawer.box.centre + (selected ? drawer.normal * 0.5F : QVector3D());
    BoxInstance box;
    put(box.centre, centre);
    put(box.half, drawer.box.half);
    put(box.colour, kindColour(drawer.kind, palette) * (0.35F + 0.65F * drawer.heat));
    box.colour[3] = selected ? 3.0F : look.hoverDrawer == index ? 2.0F : 1.0F;
    box.misc[0] = 1;
    box.misc[1] = noise(index + 7919);
    out.boxes.push_back(box);

    const float depth = std::abs(QVector3D::dotProduct(drawer.box.half, drawer.normal));
    const float width = drawer.box.half.x() + drawer.box.half.z() - depth;
    addLabel(out, labels.drawerLabel(city, index), centre + drawer.normal * (depth + 0.03F),
             drawer.normal, width * 0.92F, 0.27F, white, 1.0F);
  }
  return out;
}

}  // namespace waku::cyberspace
