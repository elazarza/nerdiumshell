#pragma once

#include <QString>
#include <QVector3D>
#include <atomic>
#include <vector>

namespace waku::cyberspace {

// A folder as a city (the "cyberspace" live wallpaper): the folder's own files are the drawers of
// a core tower in the middle, each subfolder is a tower around it, and what a subfolder holds
// (its own folders first, then its files) are the drawers on its faces. Only names, sizes and dates
// are read, never a file's contents, and every count is bounded (Limits), so a huge folder costs no
// more than a small one.

struct Limits {
  int maxTowers = 64;      // subfolders drawn; the rest are counted in Listing::moreFolders
  int maxDrawers = 200;    // files drawn per folder; the rest are counted in moreFiles
  int maxExamined = 4000;  // directory entries looked at per folder before the scan stops
};

struct FileInfo {
  QString name;
  qint64 size = 0;
  qint64 modifiedMs = 0;  // since the epoch
};

struct FolderInfo {
  QString name;
  QString path;
  std::vector<QString> folders;  // the folders in it, by name; with `files` at most maxDrawers
  std::vector<FileInfo> files;   // by name
  int moreFiles = 0;  // folders and files beyond those (a lower bound once maxExamined was reached)
  int itemCount = 0;  // files and folders seen in it
};

struct Listing {
  bool ok = false;  // the folder exists and could be read
  QString path;     // absolute, forward slashes
  QString name;
  std::vector<FolderInfo> folders;  // at most Limits::maxTowers, by name
  std::vector<FileInfo> files;
  int moreFolders = 0;
  int moreFiles = 0;
};

// Reads `path` and one level below it. Hidden and system entries, names starting with a dot and
// links to folders are left out. Blocking: call it off the GUI thread; `cancel` set to true makes
// it return early (the result is then not ok).
Listing scanFolder(const QString& path, const Limits& limits = {},
                   const std::atomic_bool* cancel = nullptr);

// The folder above `path`, or an empty string at a drive's root.
QString parentFolder(const QString& path);

enum class FileKind { Other, Document, Image, Audio, Video, Code, Archive, Program, Folder };
FileKind fileKind(const QString& name);

struct Box {
  QVector3D centre;
  QVector3D half;
};

struct Drawer {
  int tower = 0;
  Box box;
  QVector3D normal;  // out of the tower's face
  FileKind kind = FileKind::Other;
  bool folder = false;  // a folder inside the tower's folder, not a file
  float heat = 0;       // 1: changed now, falling towards 0 over the months
  QString name;
  QString path;
  qint64 size = 0;
  qint64 modifiedMs = 0;
};

struct Tower {
  QString name;
  QString path;
  Box box;
  bool core = false;  // the city's own folder
  int firstDrawer = 0;
  int drawerCount = 0;
  int more = 0;  // files not drawn
  int itemCount = 0;
};

struct City {
  QString path;
  QString name;
  std::vector<Tower> towers;  // towers[0] is the core
  std::vector<Drawer> drawers;
  float radius = 0;  // of the circle around every tower
  float height = 0;  // of the tallest tower
  int moreFolders = 0;
};

// Lays a listing out: the core at the origin, the towers on a grid around it, nearest first.
// `nowMs` is the time the drawers' heat is measured against.
City buildCity(const Listing& listing, qint64 nowMs);

struct Hit {
  int tower = -1;
  int drawer = -1;  // set when a drawer was hit (tower is then its tower)
  float distance = 0;
};

// What a ray from `origin` along `direction` (normalised) hits first.
Hit pick(const City& city, const QVector3D& origin, const QVector3D& direction);

// The tower `point` is inside of, or -1: flying into a tower goes into its folder.
int towerAround(const City& city, const QVector3D& point);
// The tower nearest to `point` on the ground, no further than `reach` from its wall, or -1.
int towerNear(const City& city, const QVector3D& point, float reach);

// What Enter does in flight. A tower is a folder to go into, and its faces are covered with the
// drawers of its files, so pointing at a folder mostly points at one of those: Enter goes into
// the folder of the chosen tower (`targetTower`), else of the tower pointed at, drawer or not.
// Only the core (tower 0) is the folder already shown: there Enter opens the chosen drawer
// (`selectedDrawer`), or chooses the one pointed at.
struct EnterAction {
  enum Kind { Nothing, GoInto, Open, Choose };
  Kind kind = Nothing;
  int index = -1;  // the tower to go into, or the drawer to open or choose
};
EnterAction enterAction(int targetTower, int selectedDrawer, const Hit& pointed);

// "12 KB", "3.4 MB".
QString sizeText(qint64 bytes);

}  // namespace waku::cyberspace
