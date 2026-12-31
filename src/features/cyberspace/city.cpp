#include "features/cyberspace/city.h"

#include <QDateTime>
#include <QDir>
#include <QDirIterator>
#include <QFileInfo>
#include <QHash>
#include <QPoint>
#include <algorithm>
#include <cmath>

namespace waku::cyberspace {
namespace {

constexpr float kPitch = 24.0F;        // between tower centres
constexpr float kTowerHalf = 5.0F;     // half a tower's side
constexpr float kCoreHalf = 7.0F;      // the core is wider
constexpr float kRowHeight = 1.2F;     // one row of drawers
constexpr float kDrawerHeight = 0.4F;  // half the height of a drawer
constexpr float kDrawerDepth = 0.25F;  // half of how far it stands out
constexpr float kBase = 3.0F;          // below the first row
constexpr float kCrown = 3.0F;         // above the last row, where the name is
constexpr int kColumns = 2;            // drawers side by side on a face

bool byName(const QString& a, const QString& b) {
  const int c = a.compare(b, Qt::CaseInsensitive);
  return c != 0 ? c < 0 : a < b;
}

struct Raw {
  std::vector<FileInfo> files;
  std::vector<QString> folders;
  int examined = 0;
  bool ok = false;
};

// One folder's entries, unsorted, at most `maxExamined` of them.
Raw readFolder(const QString& path, int maxExamined, const std::atomic_bool* cancel) {
  Raw raw;
  const QDir dir(path);
  if (!dir.exists() || !dir.isReadable()) return raw;
  raw.ok = true;
  QDirIterator it(path, QDir::Dirs | QDir::Files | QDir::NoDotAndDotDot);
  while (it.hasNext() && raw.examined < maxExamined) {
    if (cancel && cancel->load()) {
      raw.ok = false;
      return raw;
    }
    const QFileInfo info = it.nextFileInfo();
    const QString name = info.fileName();
    if (name.startsWith(QLatin1Char('.'))) continue;
    ++raw.examined;
    if (info.isDir()) {
      if (info.isSymLink() || info.isJunction()) continue;
      raw.folders.push_back(name);
    } else {
      raw.files.push_back({name, info.size(), info.lastModified().toMSecsSinceEpoch()});
    }
  }
  return raw;
}

// The first `keep` files by name; returns how many were dropped.
int trimFiles(std::vector<FileInfo>& files, int keep) {
  std::sort(files.begin(), files.end(),
            [](const FileInfo& a, const FileInfo& b) { return byName(a.name, b.name); });
  const int more = std::max(0, static_cast<int>(files.size()) - keep);
  if (more > 0) files.resize(static_cast<size_t>(keep));
  return more;
}

QString cleanPath(const QString& path) {
  QString p = QDir::cleanPath(QDir::fromNativeSeparators(path));
  if (p.size() == 2 && p[1] == QLatin1Char(':')) p += QLatin1Char('/');
  return p;
}

QString joinPath(const QString& folder, const QString& name) {
  return folder.endsWith(QLatin1Char('/')) ? folder + name : folder + QLatin1Char('/') + name;
}

float heatOf(qint64 modifiedMs, qint64 nowMs) {
  const double days = std::max<double>(0.0, static_cast<double>(nowMs - modifiedMs)) / 86400000.0;
  return static_cast<float>(std::exp(-days / 30.0));
}

int rowsFor(int drawers) {
  const int perRow = kColumns * 4;
  return std::max(3, (drawers + perRow - 1) / perRow);
}

// Grid cells around the origin, nearest first, the origin itself left out.
std::vector<QPoint> cells(int count) {
  std::vector<QPoint> out;
  int ring = 1;
  while (static_cast<int>(out.size()) < count) {
    for (int x = -ring; x <= ring; ++x) {
      for (int y = -ring; y <= ring; ++y) {
        if (std::max(std::abs(x), std::abs(y)) == ring) out.emplace_back(x, y);
      }
    }
    ++ring;
  }
  std::stable_sort(out.begin(), out.end(), [](const QPoint& a, const QPoint& b) {
    return a.x() * a.x() + a.y() * a.y() < b.x() * b.x() + b.y() * b.y();
  });
  out.resize(static_cast<size_t>(count));
  return out;
}

void addDrawers(City& city, int towerIndex, const QString& folder,
                const std::vector<QString>& folders, const std::vector<FileInfo>& files,
                qint64 nowMs) {
  Tower& tower = city.towers[static_cast<size_t>(towerIndex)];
  tower.firstDrawer = static_cast<int>(city.drawers.size());
  const int folderCount = static_cast<int>(folders.size());
  tower.drawerCount = folderCount + static_cast<int>(files.size());
  const float half = tower.box.half.x();
  const float bottom = tower.box.centre.y() - tower.box.half.y();
  const float width = half / static_cast<float>(kColumns) - 0.5F;  // half a drawer's width
  static const QVector3D normals[4] = {{0, 0, 1}, {1, 0, 0}, {0, 0, -1}, {-1, 0, 0}};
  for (int i = 0; i < tower.drawerCount; ++i) {
    const bool isFolder = i < folderCount;
    const FileInfo file = isFolder ? FileInfo{folders[static_cast<size_t>(i)], 0, 0}
                                   : files[static_cast<size_t>(i - folderCount)];
    const int perRow = kColumns * 4;
    const int row = i / perRow;
    const int face = (i % perRow) / kColumns;
    const int column = i % kColumns;
    const QVector3D n = normals[face];
    const QVector3D right = QVector3D::crossProduct(QVector3D(0, 1, 0), n);
    // Columns left to right as seen from outside.
    const float along = (static_cast<float>(column) + 0.5F) * (2 * half / kColumns) - half;
    Drawer d;
    d.tower = towerIndex;
    d.normal = n;
    d.box.centre = QVector3D(tower.box.centre.x(), 0, tower.box.centre.z()) +
                   n * (half + kDrawerDepth) + right * along +
                   QVector3D(0, bottom + kBase + (static_cast<float>(row) + 0.5F) * kRowHeight, 0);
    const QVector3D across(std::abs(right.x()), 0, std::abs(right.z()));
    const QVector3D out(std::abs(n.x()), 0, std::abs(n.z()));
    d.box.half = across * width + out * kDrawerDepth + QVector3D(0, kDrawerHeight, 0);
    d.folder = isFolder;
    d.kind = isFolder ? FileKind::Folder : fileKind(file.name);
    d.heat = isFolder ? 1.0F : heatOf(file.modifiedMs, nowMs);
    d.name = file.name;
    d.path = joinPath(folder, file.name);
    d.size = file.size;
    d.modifiedMs = file.modifiedMs;
    city.drawers.push_back(std::move(d));
  }
}

Box towerBox(float x, float z, float half, int drawers, int itemCount) {
  // Rows for the drawers, and a little more for a folder that holds much (mostly folders).
  const float extra = std::min(24.0F, std::log2(1.0F + static_cast<float>(itemCount)) * 3.0F);
  const float height =
      std::max(12.0F, kBase + static_cast<float>(rowsFor(drawers)) * kRowHeight + kCrown) + extra;
  return {QVector3D(x, height / 2, z), QVector3D(half, height / 2, half)};
}

}  // namespace

Listing scanFolder(const QString& path, const Limits& limits, const std::atomic_bool* cancel) {
  Listing out;
  out.path = cleanPath(path);
  out.name = QFileInfo(out.path).fileName();
  if (out.name.isEmpty()) out.name = out.path;
  Raw raw = readFolder(out.path, limits.maxExamined, cancel);
  if (!raw.ok) return out;
  out.moreFiles = trimFiles(raw.files, limits.maxDrawers);
  out.files = std::move(raw.files);
  std::sort(raw.folders.begin(), raw.folders.end(), byName);
  out.moreFolders = std::max(0, static_cast<int>(raw.folders.size()) - limits.maxTowers);
  if (out.moreFolders > 0) raw.folders.resize(static_cast<size_t>(limits.maxTowers));
  for (const QString& name : raw.folders) {
    FolderInfo folder;
    folder.name = name;
    folder.path = joinPath(out.path, name);
    Raw inner = readFolder(folder.path, limits.maxExamined, cancel);
    if (cancel && cancel->load()) return out;
    folder.itemCount = inner.examined;
    std::sort(inner.folders.begin(), inner.folders.end(), byName);
    const int keptFolders = std::min(static_cast<int>(inner.folders.size()), limits.maxDrawers);
    folder.moreFiles = static_cast<int>(inner.folders.size()) - keptFolders +
                       trimFiles(inner.files, limits.maxDrawers - keptFolders);
    inner.folders.resize(static_cast<size_t>(keptFolders));
    folder.folders = std::move(inner.folders);
    folder.files = std::move(inner.files);
    out.folders.push_back(std::move(folder));
  }
  out.ok = true;
  return out;
}

QString parentFolder(const QString& path) {
  const QString clean = cleanPath(path);
  QDir dir(clean);
  if (dir.isRoot() || !dir.cdUp()) return {};
  const QString up = cleanPath(dir.absolutePath());
  return up == clean ? QString() : up;
}

FileKind fileKind(const QString& name) {
  static const QHash<QString, FileKind> kinds = [] {
    QHash<QString, FileKind> map;
    const auto add = [&map](FileKind kind, std::initializer_list<const char*> list) {
      for (const char* ext : list) map.insert(QString::fromLatin1(ext), kind);
    };
    add(FileKind::Document, {"txt", "md", "pdf", "doc", "docx", "odt", "rtf", "xls", "xlsx", "csv",
                             "ppt", "pptx", "epub"});
    add(FileKind::Image, {"png", "jpg", "jpeg", "gif", "webp", "bmp", "svg", "ico", "tif", "tiff",
                          "heic", "psd", "avif"});
    add(FileKind::Audio, {"mp3", "wav", "flac", "ogg", "m4a", "aac", "opus", "wma"});
    add(FileKind::Video, {"mp4", "mkv", "mov", "avi", "webm", "wmv", "m4v"});
    add(FileKind::Code,
        {"c",    "h",    "cpp",  "hpp", "cs",  "js",  "ts", "tsx",  "jsx", "py",
         "rs",   "go",   "java", "kt",  "qml", "ps1", "sh", "json", "xml", "yml",
         "yaml", "toml", "html", "css", "sql", "lua", "rb", "php",  "ini", "cmake"});
    add(FileKind::Archive, {"zip", "7z", "rar", "tar", "gz", "xz", "bz2", "iso", "cab"});
    add(FileKind::Program, {"exe", "msi", "dll", "bat", "cmd", "lnk", "appx", "msix", "com"});
    return map;
  }();
  const int dot = static_cast<int>(name.lastIndexOf(QLatin1Char('.')));
  if (dot < 0) return FileKind::Other;
  return kinds.value(name.mid(dot + 1).toLower(), FileKind::Other);
}

City buildCity(const Listing& listing, qint64 nowMs) {
  City city;
  city.path = listing.path;
  city.name = listing.name;
  city.moreFolders = listing.moreFolders;
  city.towers.reserve(listing.folders.size() + 1);

  Tower core;
  core.name = listing.name;
  core.path = listing.path;
  core.core = true;
  core.more = listing.moreFiles;
  core.itemCount = static_cast<int>(listing.files.size() + listing.folders.size());
  core.box = towerBox(0, 0, kCoreHalf, static_cast<int>(listing.files.size()), core.itemCount);
  city.towers.push_back(core);
  addDrawers(city, 0, listing.path, {}, listing.files, nowMs);

  const std::vector<QPoint> grid = cells(static_cast<int>(listing.folders.size()));
  for (size_t i = 0; i < listing.folders.size(); ++i) {
    const FolderInfo& folder = listing.folders[i];
    Tower tower;
    tower.name = folder.name;
    tower.path = folder.path;
    tower.more = folder.moreFiles;
    tower.itemCount = folder.itemCount;
    tower.box =
        towerBox(static_cast<float>(grid[i].x()) * kPitch, static_cast<float>(grid[i].y()) * kPitch,
                 kTowerHalf, static_cast<int>(folder.folders.size() + folder.files.size()),
                 folder.itemCount);
    city.towers.push_back(tower);
    addDrawers(city, static_cast<int>(city.towers.size()) - 1, folder.path, folder.folders,
               folder.files, nowMs);
  }

  for (const Tower& tower : city.towers) {
    const float reach =
        std::hypot(tower.box.centre.x(), tower.box.centre.z()) + tower.box.half.x() * 1.5F;
    city.radius = std::max(city.radius, reach);
    city.height = std::max(city.height, tower.box.half.y() * 2);
  }
  city.radius = std::max(city.radius, 40.0F);
  return city;
}

namespace {

// The distance along the ray at which it enters `box`, or a negative number when it misses.
float enters(const Box& box, const QVector3D& origin, const QVector3D& direction) {
  float tMin = 0;
  float tMax = 1e30F;
  for (int axis = 0; axis < 3; ++axis) {
    const float o = origin[axis];
    const float d = direction[axis];
    const float lo = box.centre[axis] - box.half[axis];
    const float hi = box.centre[axis] + box.half[axis];
    if (std::abs(d) < 1e-8F) {
      if (o < lo || o > hi) return -1;
      continue;
    }
    float t0 = (lo - o) / d;
    float t1 = (hi - o) / d;
    if (t0 > t1) std::swap(t0, t1);
    tMin = std::max(tMin, t0);
    tMax = std::min(tMax, t1);
    if (tMin > tMax) return -1;
  }
  return tMin;
}

}  // namespace

Hit pick(const City& city, const QVector3D& origin, const QVector3D& direction) {
  Hit best;
  float nearest = 1e30F;
  for (size_t i = 0; i < city.towers.size(); ++i) {
    const float t = enters(city.towers[i].box, origin, direction);
    if (t >= 0 && t < nearest) {
      nearest = t;
      best = {static_cast<int>(i), -1, t};
    }
  }
  for (size_t i = 0; i < city.drawers.size(); ++i) {
    const float t = enters(city.drawers[i].box, origin, direction);
    if (t >= 0 && t < nearest) {
      nearest = t;
      best = {city.drawers[i].tower, static_cast<int>(i), t};
    }
  }
  return best;
}

int towerAround(const City& city, const QVector3D& point) {
  for (size_t i = 0; i < city.towers.size(); ++i) {
    const Box& box = city.towers[i].box;
    if (std::abs(point.x() - box.centre.x()) < box.half.x() &&
        std::abs(point.z() - box.centre.z()) < box.half.z() &&
        point.y() < box.centre.y() + box.half.y()) {
      return static_cast<int>(i);
    }
  }
  return -1;
}

int towerNear(const City& city, const QVector3D& point, float reach) {
  int best = -1;
  float nearest = reach;
  for (size_t i = 0; i < city.towers.size(); ++i) {
    const Box& box = city.towers[i].box;
    const float dx = std::max(0.0F, std::abs(point.x() - box.centre.x()) - box.half.x());
    const float dz = std::max(0.0F, std::abs(point.z() - box.centre.z()) - box.half.z());
    const float distance = std::hypot(dx, dz);
    if (distance <= nearest) {
      nearest = distance;
      best = static_cast<int>(i);
    }
  }
  return best;
}

EnterAction enterAction(int targetTower, int selectedDrawer, const Hit& pointed) {
  const int tower = targetTower > 0 ? targetTower : pointed.tower;
  if (tower > 0) return {EnterAction::GoInto, tower};
  if (selectedDrawer >= 0) return {EnterAction::Open, selectedDrawer};
  if (pointed.drawer >= 0) return {EnterAction::Choose, pointed.drawer};
  return {};
}

QString sizeText(qint64 bytes) {
  if (bytes < 1024) return QStringLiteral("%1 B").arg(bytes);
  static const char* units[] = {"KB", "MB", "GB", "TB"};
  double value = static_cast<double>(bytes) / 1024.0;
  int unit = 0;
  while (value >= 1024.0 && unit < 3) {
    value /= 1024.0;
    ++unit;
  }
  return QStringLiteral("%1 %2")
      .arg(value, 0, 'f', value < 10 ? 1 : 0)
      .arg(QLatin1String(units[unit]));
}

}  // namespace waku::cyberspace
