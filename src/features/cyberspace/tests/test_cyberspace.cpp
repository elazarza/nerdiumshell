#include <gtest/gtest.h>

#include <QDir>
#include <QFile>
#include <QTemporaryDir>
#include <atomic>
#include <cmath>
#include <set>

#include "features/cyberspace/camera.h"
#include "features/cyberspace/city.h"
#include "features/cyberspace/scene.h"

using namespace waku::cyberspace;

namespace {

void touch(const QString& path, int bytes = 1) {
  QFile file(path);
  ASSERT_TRUE(file.open(QIODevice::WriteOnly));
  file.write(QByteArray(bytes, 'x'));
}

Listing listingOf(int folders, int filesEach, int own) {
  Listing listing;
  listing.ok = true;
  listing.path = QStringLiteral("C:/mock");
  listing.name = QStringLiteral("mock");
  for (int i = 0; i < own; ++i)
    listing.files.push_back({QStringLiteral("own%1.txt").arg(i), 10, 0});
  for (int f = 0; f < folders; ++f) {
    FolderInfo folder;
    folder.name = QStringLiteral("folder%1").arg(f);
    folder.path = listing.path + QLatin1Char('/') + folder.name;
    for (int i = 0; i < filesEach; ++i) {
      folder.files.push_back({QStringLiteral("file%1.png").arg(i), 10, 0});
    }
    folder.itemCount = filesEach;
    listing.folders.push_back(folder);
  }
  return listing;
}

bool overlap(const Box& a, const Box& b) {
  for (int axis = 0; axis < 3; ++axis) {
    if (std::abs(a.centre[axis] - b.centre[axis]) >= a.half[axis] + b.half[axis] - 1e-3F) {
      return false;
    }
  }
  return true;
}

}  // namespace

TEST(CyberspaceScan, ReadsNamesOneLevelDownAndSkipsDotNames) {
  QTemporaryDir dir;
  ASSERT_TRUE(dir.isValid());
  QDir root(dir.path());
  ASSERT_TRUE(root.mkpath(QStringLiteral("music/deep")));
  ASSERT_TRUE(root.mkpath(QStringLiteral(".secret")));
  touch(root.filePath(QStringLiteral("b.txt")), 2048);
  touch(root.filePath(QStringLiteral("A.txt")));
  touch(root.filePath(QStringLiteral(".hidden")));
  touch(root.filePath(QStringLiteral("music/song.mp3")));
  touch(root.filePath(QStringLiteral("music/deep/far.mp3")));

  const Listing listing = scanFolder(dir.path());
  ASSERT_TRUE(listing.ok);
  ASSERT_EQ(listing.files.size(), 2U);
  EXPECT_EQ(listing.files[0].name, QStringLiteral("A.txt"));
  EXPECT_EQ(listing.files[1].name, QStringLiteral("b.txt"));
  EXPECT_EQ(listing.files[1].size, 2048);
  ASSERT_EQ(listing.folders.size(), 1U);
  EXPECT_EQ(listing.folders[0].name, QStringLiteral("music"));
  ASSERT_EQ(listing.folders[0].files.size(), 1U);  // not what is in music/deep
  EXPECT_EQ(listing.folders[0].files[0].name, QStringLiteral("song.mp3"));
  EXPECT_EQ(listing.folders[0].itemCount, 2);
  // The folders in a folder are on its tower too.
  ASSERT_EQ(listing.folders[0].folders.size(), 1U);
  EXPECT_EQ(listing.folders[0].folders[0], QStringLiteral("deep"));
}

TEST(CyberspaceCity, AFoldersOwnFoldersAreDrawersBeforeItsFiles) {
  Listing listing = listingOf(1, 2, 0);
  listing.folders[0].folders = {QStringLiteral("inner")};
  const City city = buildCity(listing, 0);
  const Tower& tower = city.towers[1];
  ASSERT_EQ(tower.drawerCount, 3);
  const Drawer& first = city.drawers[static_cast<size_t>(tower.firstDrawer)];
  EXPECT_TRUE(first.folder);
  EXPECT_EQ(first.kind, FileKind::Folder);
  EXPECT_EQ(first.path, QStringLiteral("C:/mock/folder0/inner"));
  EXPECT_FALSE(city.drawers[static_cast<size_t>(tower.firstDrawer) + 1].folder);
}

TEST(CyberspaceCity, TheTowerAPointIsInsideOfAndTheOneNearIt) {
  const City city = buildCity(listingOf(4, 1, 1), 0);
  const Box& box = city.towers[2].box;
  EXPECT_EQ(towerAround(city, box.centre), 2);
  EXPECT_EQ(towerAround(city, box.centre + QVector3D(box.half.x() - 0.1F, 0, 0)), 2);
  // Beside it, and above its roof, is outside.
  const QVector3D beside = box.centre + QVector3D(box.half.x() + 3.0F, 0, 0);
  EXPECT_EQ(towerAround(city, beside), -1);
  EXPECT_EQ(towerAround(city, box.centre + QVector3D(0, box.half.y() + 1.0F, 0)), -1);
  EXPECT_EQ(towerNear(city, beside, 5.0F), 2);
  EXPECT_EQ(towerNear(city, beside, 1.0F), -1);
}

TEST(CyberspaceScan, IsBoundedInFilesAndFolders) {
  QTemporaryDir dir;
  ASSERT_TRUE(dir.isValid());
  QDir root(dir.path());
  for (int i = 0; i < 12; ++i)
    touch(root.filePath(QStringLiteral("f%1.txt").arg(i, 2, 10, QLatin1Char('0'))));
  for (int i = 0; i < 5; ++i) ASSERT_TRUE(root.mkpath(QStringLiteral("d%1").arg(i)));

  Limits limits;
  limits.maxDrawers = 10;
  limits.maxTowers = 3;
  const Listing listing = scanFolder(dir.path(), limits);
  ASSERT_TRUE(listing.ok);
  EXPECT_EQ(listing.files.size(), 10U);
  EXPECT_EQ(listing.moreFiles, 2);
  EXPECT_EQ(listing.folders.size(), 3U);
  EXPECT_EQ(listing.moreFolders, 2);
}

TEST(CyberspaceScan, AMissingFolderIsNotOkAndACancelledScanStops) {
  EXPECT_FALSE(scanFolder(QStringLiteral("Z:/no/such/folder/here")).ok);
  QTemporaryDir dir;
  ASSERT_TRUE(dir.isValid());
  touch(QDir(dir.path()).filePath(QStringLiteral("a.txt")));
  std::atomic_bool cancel{true};
  EXPECT_FALSE(scanFolder(dir.path(), {}, &cancel).ok);
}

TEST(CyberspaceScan, ParentFolderStopsAtTheDriveRoot) {
  EXPECT_EQ(parentFolder(QStringLiteral("C:/Users/someone")), QStringLiteral("C:/Users"));
  EXPECT_EQ(parentFolder(QStringLiteral("C:/Users")), QStringLiteral("C:/"));
  EXPECT_EQ(parentFolder(QStringLiteral("C:/")), QString());
}

TEST(CyberspaceCity, FileKindsByExtension) {
  EXPECT_EQ(fileKind(QStringLiteral("a.PNG")), FileKind::Image);
  EXPECT_EQ(fileKind(QStringLiteral("a.tar.gz")), FileKind::Archive);
  EXPECT_EQ(fileKind(QStringLiteral("main.cpp")), FileKind::Code);
  EXPECT_EQ(fileKind(QStringLiteral("README")), FileKind::Other);
}

TEST(CyberspaceCity, OneTowerPerFolderAroundACoreAndNoneOverlap) {
  const City city = buildCity(listingOf(20, 30, 5), 0);
  ASSERT_EQ(city.towers.size(), 21U);
  EXPECT_TRUE(city.towers[0].core);
  EXPECT_EQ(city.towers[0].drawerCount, 5);
  EXPECT_EQ(city.drawers.size(), 20U * 30U + 5U);
  for (size_t a = 0; a < city.towers.size(); ++a) {
    EXPECT_NEAR(city.towers[a].box.centre.y(), city.towers[a].box.half.y(), 1e-3F);  // on the floor
    for (size_t b = a + 1; b < city.towers.size(); ++b) {
      EXPECT_FALSE(overlap(city.towers[a].box, city.towers[b].box)) << a << " and " << b;
    }
    EXPECT_LE(std::hypot(city.towers[a].box.centre.x(), city.towers[a].box.centre.z()),
              city.radius);
  }
}

TEST(CyberspaceCity, DrawersSitOnTheirTowersFacesWithoutOverlapping) {
  const City city = buildCity(listingOf(1, 200, 0), 0);
  const Tower& tower = city.towers[1];
  ASSERT_EQ(tower.drawerCount, 200);
  const float top = tower.box.centre.y() + tower.box.half.y();
  for (int i = 0; i < tower.drawerCount; ++i) {
    const Drawer& d = city.drawers[static_cast<size_t>(tower.firstDrawer + i)];
    EXPECT_EQ(d.tower, 1);
    EXPECT_LT(d.box.centre.y() + d.box.half.y(), top);
    // It stands out of the face it is on.
    const QVector3D out = d.box.centre - tower.box.centre;
    EXPECT_GT(QVector3D::dotProduct(out, d.normal), tower.box.half.x());
    for (int j = i + 1; j < tower.drawerCount; ++j) {
      ASSERT_FALSE(overlap(d.box, city.drawers[static_cast<size_t>(tower.firstDrawer + j)].box))
          << i << " and " << j;
    }
  }
  EXPECT_EQ(city.drawers[static_cast<size_t>(tower.firstDrawer)].path,
            QStringLiteral("C:/mock/folder0/file0.png"));
}

TEST(CyberspaceCity, RecentFilesAreHotter) {
  Listing listing = listingOf(0, 0, 0);
  const qint64 day = 86400000;
  listing.files.push_back({QStringLiteral("new.txt"), 1, 100 * day});
  listing.files.push_back({QStringLiteral("old.txt"), 1, 0});
  const City city = buildCity(listing, 100 * day);
  EXPECT_NEAR(city.drawers[0].heat, 1.0F, 1e-3F);
  EXPECT_LT(city.drawers[1].heat, 0.1F);
}

TEST(CyberspaceCity, ARayPicksTheDrawerInFrontOfItsTower) {
  const City city = buildCity(listingOf(3, 8, 8), 0);
  const Drawer& drawer = city.drawers[0];
  const QVector3D eye = drawer.box.centre + drawer.normal * 8;  // short of the next tower
  const Hit hit = pick(city, eye, -drawer.normal);
  EXPECT_EQ(hit.drawer, 0);
  EXPECT_EQ(hit.tower, 0);
  EXPECT_NEAR(hit.distance, 8 - 0.25F, 0.01F);

  // Above the drawers, the tower itself.
  const Tower& core = city.towers[0];
  const QVector3D high(eye.x(), core.box.half.y() * 2 - 0.5F, eye.z());
  const Hit tower = pick(city, high, -drawer.normal);
  EXPECT_EQ(tower.tower, 0);
  EXPECT_EQ(tower.drawer, -1);
  // Into the sky, nothing.
  EXPECT_EQ(pick(city, eye, QVector3D(0, 1, 0)).tower, -1);
}

TEST(CyberspaceCamera, LooksWhereItIsPointed) {
  const Pose pose = lookingAt(QVector3D(0, 10, 50), QVector3D(0, 10, 0));
  EXPECT_NEAR(pose.yaw, 0, 1e-4F);
  EXPECT_NEAR(pose.pitch, 0, 1e-4F);
  EXPECT_NEAR(forwardOf(pose).z(), -1, 1e-4F);
  EXPECT_NEAR(rightOf(pose).x(), 1, 1e-4F);
  // The middle of the view is straight ahead; the right of the view is to the right.
  EXPECT_NEAR(rayThrough(pose, 1.6F, 0.5F, 0.5F).z(), -1, 1e-4F);
  EXPECT_GT(rayThrough(pose, 1.6F, 1.0F, 0.5F).x(), 0.3F);
  EXPECT_GT(rayThrough(pose, 1.6F, 0.5F, 0.0F).y(), 0.3F);
}

TEST(CyberspaceCamera, ProjectsAPointAheadIntoDirect3DClipSpace) {
  const Pose pose = lookingAt(QVector3D(0, 0, 10), QVector3D(0, 0, 0));
  const QMatrix4x4 m = projectionMatrix(1.5F) * viewMatrix(pose);
  const QVector4D clip = m * QVector4D(0, 0, 0, 1);
  EXPECT_NEAR(clip.x(), 0, 1e-4F);
  EXPECT_GT(clip.w(), 0);
  EXPECT_GT(clip.z() / clip.w(), 0);
  EXPECT_LT(clip.z() / clip.w(), 1);
}

TEST(CyberspaceCamera, DriftsOutsideTheTowersAndKeepsMoving) {
  const float radius = 120;
  const float height = 40;
  QVector3D last;
  for (int s = 0; s < 600; s += 10) {
    const Pose pose = driftPose(static_cast<float>(s), radius, height);
    EXPECT_GE(pose.position.y(), 8.0F);
    EXPECT_GT(std::hypot(pose.position.x(), pose.position.z()), radius * 0.5F);
    EXPECT_GT((pose.position - last).length(), 1.0F);
    last = pose.position;
  }
}

TEST(CyberspaceCamera, FliesToAPoseAndSteeringCancelsTheFlight) {
  Camera camera;
  camera.setBounds(100, 40);
  camera.jump(lookingAt(QVector3D(0, 10, 100), QVector3D(0, 10, 0)));
  const Pose target = lookingAt(QVector3D(50, 20, 0), QVector3D(0, 20, 0));
  camera.flyTo(target, 1.0F);
  EXPECT_TRUE(camera.travelling());
  for (int i = 0; i < 12; ++i) camera.advance(0.1F, {}, true);
  EXPECT_FALSE(camera.travelling());
  EXPECT_NEAR((camera.pose().position - target.position).length(), 0, 1e-3F);
  EXPECT_NEAR(camera.pose().yaw, target.yaw, 1e-3F);

  camera.flyTo(lookingAt(QVector3D(0, 10, 100), QVector3D()), 5.0F);
  Steering forward;
  forward.forward = 1;
  camera.advance(0.1F, forward, true);
  EXPECT_FALSE(camera.travelling());
  // Forward is along the view: towards -X here.
  for (int i = 0; i < 10; ++i) camera.advance(0.1F, forward, true);
  EXPECT_LT(camera.pose().position.x(), 45.0F);
}

TEST(CyberspaceCity, EnterGoesIntoTheFolderEvenWhenAFileOnItIsPointedAt) {
  // A tower's faces are covered with drawers: pointing at folder 3 hits one of its files.
  EnterAction action = enterAction(-1, -1, Hit{3, 17, 10});
  EXPECT_EQ(action.kind, EnterAction::GoInto);
  EXPECT_EQ(action.index, 3);
  // A file on folder 3 was chosen with a click: Enter still goes into the folder.
  action = enterAction(3, 17, Hit{});
  EXPECT_EQ(action.kind, EnterAction::GoInto);
  EXPECT_EQ(action.index, 3);
  // The chosen tower wins over the one pointed at.
  EXPECT_EQ(enterAction(2, -1, Hit{5, -1, 10}).index, 2);
}

TEST(CyberspaceCity, EnterOnTheCoreOpensOrChoosesAFile) {
  // The core (tower 0) is the folder shown: its chosen file is opened.
  EnterAction action = enterAction(0, 4, Hit{});
  EXPECT_EQ(action.kind, EnterAction::Open);
  EXPECT_EQ(action.index, 4);
  // Nothing chosen, a core file pointed at: it is chosen first.
  action = enterAction(-1, -1, Hit{0, 6, 10});
  EXPECT_EQ(action.kind, EnterAction::Choose);
  EXPECT_EQ(action.index, 6);
  // The core itself, or nothing at all.
  EXPECT_EQ(enterAction(-1, -1, Hit{0, -1, 10}).kind, EnterAction::Nothing);
  EXPECT_EQ(enterAction(-1, -1, Hit{}).kind, EnterAction::Nothing);
}

// The PC keyboard's codes for the places of W, A and D.
constexpr quint32 kScanW = 0x11;
constexpr quint32 kScanA = 0x1E;
constexpr quint32 kScanD = 0x20;

TEST(CyberspaceKeys, TheLetterKeysSteerByTheirPlaceInAnyKeyboardLayout) {
  HeldKeys keys;
  // A Hebrew layout: the key where W is types an apostrophe, the key where D is types Gimel.
  keys.press(Qt::Key_Apostrophe, kScanW);
  keys.press(0x05D2, kScanD);
  EXPECT_FLOAT_EQ(keys.steering().forward, 1);
  EXPECT_FLOAT_EQ(keys.steering().right, 1);
  keys.release(Qt::Key_Apostrophe, kScanW);
  keys.release(0x05D2, kScanD);
  EXPECT_FALSE(keys.steering().any());
}

TEST(CyberspaceKeys, AKeyLetGoAfterShiftIsNoLongerHeld) {
  HeldKeys keys;
  // With Shift the same key types another character, so its release names another key.
  keys.press(Qt::Key_Shift, 0x2A);
  keys.press(Qt::Key_W, kScanW);
  EXPECT_TRUE(keys.steering().boost);
  keys.release(Qt::Key_Shift, 0x2A);
  keys.release(Qt::Key_Apostrophe, kScanW);
  EXPECT_FALSE(keys.steering().any());
  EXPECT_FALSE(keys.steering().boost);
}

TEST(CyberspaceKeys, WithoutAPlaceTheKeyItselfSteers) {
  HeldKeys keys;
  keys.press(Qt::Key_W, 0);
  keys.press(Qt::Key_A, 0);
  keys.press(Qt::Key_Space, 0);
  keys.press(Qt::Key_Right, 0);
  const Steering steering = keys.steering();
  EXPECT_FLOAT_EQ(steering.forward, 1);
  EXPECT_FLOAT_EQ(steering.right, -1);
  EXPECT_FLOAT_EQ(steering.up, 1);
  EXPECT_FLOAT_EQ(steering.turn, 1);
  keys.clear();
  EXPECT_FALSE(keys.steering().any());
}

TEST(CyberspaceKeys, TwoKeysForOneDirectionAndOppositeKeys) {
  HeldKeys keys;
  keys.press(Qt::Key_W, kScanW);
  keys.press(Qt::Key_Up, 0x148);
  keys.release(Qt::Key_Up, 0x148);
  EXPECT_FLOAT_EQ(keys.steering().forward, 1);  // W is still down
  keys.press(Qt::Key_A, kScanA);
  keys.press(Qt::Key_D, kScanD);
  EXPECT_FLOAT_EQ(keys.steering().right, 0);
}

TEST(CyberspaceCamera, StaysAboveTheFloorAndNearTheCity) {
  Camera camera;
  camera.setBounds(100, 40);
  camera.jump(lookingAt(QVector3D(0, 3, 0), QVector3D(0, -100, -1)));
  Steering down;
  down.up = -1;
  down.boost = true;
  for (int i = 0; i < 100; ++i) camera.advance(0.1F, down, true);
  EXPECT_GE(camera.pose().position.y(), 1.5F);
  Steering away;
  away.right = 1;
  away.boost = true;
  for (int i = 0; i < 2000; ++i) camera.advance(0.1F, away, true);
  EXPECT_LE(std::abs(camera.pose().position.x()), 100 * 2.5F + 200.0F);
}

TEST(CyberspaceCamera, ATowerPoseFacesTheTowerFromTheNearSideOutsideEveryTower) {
  const City city = buildCity(listingOf(8, 30, 30), 0);
  for (int tower = 0; tower < static_cast<int>(city.towers.size()); ++tower) {
    const Box& box = city.towers[static_cast<size_t>(tower)].box;
    for (const QVector3D& from :
         {QVector3D(200, 5, 20), QVector3D(0, 30, 0), QVector3D(-90, 5, -90)}) {
      const Pose pose = towerPose(city, tower, from);
      // It looks at the tower, from outside every tower.
      const QVector3D to =
          QVector3D(box.centre.x(), pose.position.y(), box.centre.z()) - pose.position;
      EXPECT_GT(QVector3D::dotProduct(forwardOf(pose), to.normalized()), 0.7F);
      for (const Tower& other : city.towers) {
        EXPECT_FALSE(std::abs(pose.position.x() - other.box.centre.x()) < other.box.half.x() &&
                     std::abs(pose.position.z() - other.box.centre.z()) < other.box.half.z())
            << "tower " << tower;
      }
    }
  }
  // Alone, it is the side the camera comes from.
  const City alone = buildCity(listingOf(0, 0, 3), 0);
  EXPECT_GT(towerPose(alone, 0, QVector3D(200, 5, 20)).position.x(), 7.0F);
}

TEST(CyberspaceLabels, TowerNamesFirstThenTheDrawersOfTwoTowers) {
  const City city = buildCity(listingOf(3, 10, 4), 0);
  LabelAtlas atlas;
  atlas.reset(city);
  EXPECT_FALSE(atlas.towerLabel(1).valid);
  std::vector<AtlasUpdate> updates;
  EXPECT_TRUE(atlas.work(100, &updates));
  EXPECT_TRUE(atlas.idle());
  EXPECT_EQ(updates.size(), 4U);
  const LabelRef name = atlas.towerLabel(1);
  ASSERT_TRUE(name.valid);
  EXPECT_GT(name.aspect, 1.0F);
  EXPECT_LT(name.uv[0], name.uv[2]);
  EXPECT_LT(name.uv[1], name.uv[3]);
  EXPECT_LE(name.uv[2], 1.0F);
  EXPECT_EQ(updates[0].image.format(), QImage::Format_Grayscale8);
  EXPECT_EQ(updates[0].image.size(), QSize(LabelAtlas::kSlotWidth, LabelAtlas::kSlotHeight));

  const int first = city.towers[1].firstDrawer;
  EXPECT_FALSE(atlas.drawerLabel(city, first).valid);
  atlas.want(city, 1);
  atlas.want(city, 2);
  atlas.work(100, nullptr);
  EXPECT_TRUE(atlas.drawerLabel(city, first).valid);
  EXPECT_TRUE(atlas.drawerLabel(city, city.towers[2].firstDrawer).valid);
  // A third tower takes the place of the first.
  atlas.want(city, 3);
  atlas.work(100, nullptr);
  EXPECT_FALSE(atlas.has(1));
  EXPECT_FALSE(atlas.drawerLabel(city, first).valid);
  EXPECT_TRUE(atlas.drawerLabel(city, city.towers[3].firstDrawer).valid);
}

TEST(CyberspaceScene, GeometryHasABoxPerTowerAndDrawerAndPullsTheChosenOneOut) {
  const City city = buildCity(listingOf(2, 6, 3), 0);
  LabelAtlas atlas;
  atlas.reset(city);
  atlas.want(city, 0);
  atlas.work(100, nullptr);
  Look look;
  const Geometry plain = buildGeometry(city, {}, look, atlas);
  EXPECT_EQ(plain.boxes.size(), city.towers.size() + city.drawers.size());
  // Each tower's name on four faces, and the core's three drawers.
  EXPECT_EQ(plain.labels.size(), city.towers.size() * 4 + 3);

  look.selectedDrawer = 0;
  const Geometry chosen = buildGeometry(city, {}, look, atlas);
  const BoxInstance& before = plain.boxes[city.towers.size()];
  const BoxInstance& after = chosen.boxes[city.towers.size()];
  const QVector3D moved(after.centre[0] - before.centre[0], after.centre[1] - before.centre[1],
                        after.centre[2] - before.centre[2]);
  EXPECT_NEAR(QVector3D::dotProduct(moved, city.drawers[0].normal), 0.5F, 1e-4F);
  EXPECT_GT(after.colour[3], before.colour[3]);
}
