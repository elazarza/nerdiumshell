#pragma once

#include <QtQml/qqmlregistration.h>

#include <QColor>
#include <QElapsedTimer>
#include <QFileSystemWatcher>
#include <QQuickItem>
#include <QTimer>
#include <atomic>
#include <memory>
#include <optional>

#include "features/cyberspace/camera.h"
#include "features/cyberspace/city.h"
#include "features/cyberspace/scene.h"

class QSGTexture;

namespace waku::cyberspace {

// A folder drawn as a city to fly through, for a live wallpaper in the style of a film's
// "cyberspace": each subfolder is a tower, each file a lit drawer on a tower's face with its name
// on it (city.h).
//
//     CyberScene { anchors.fill: parent; playing: !paused; flying: window.active }
//
// While `flying` is false the camera drifts around the city by itself and the item takes no
// input. While it is true the item is flown with the keyboard and the mouse (give it the focus):
// W A S D or the arrows move and turn, Space and C go up and down, Shift is faster, the mouse
// looks around (`mouseLook`; a drag when that is off), the wheel moves along the view. Flying into
// a tower goes into its folder. A click on a tower flies to it and a second click goes
// into its folder, which becomes the city; Enter goes into the folder of the tower chosen or
// pointed at (also when the cursor is on one of its drawers); Backspace goes to the folder above
// and Home to `home`. A click on a drawer pulls it out and a second click (or a double click, or
// O) opens the file with its program. Escape emits leaveRequested().
//
// `home` is the folder shown first ("" is the user's home folder). Folders are read on a worker
// thread: names, sizes and dates only, bounded in number (city.h: Limits), never a file's contents.
// The folder shown is watched and read again when it changes. `playing` false stops the motion and
// the drawing once the city has been drawn (a scene that starts paused shows a still); `maxFps`
// caps the frame rate. Needs the Direct3D 11 backend (`failed` otherwise).
//
// Threads: properties and input on the GUI thread; the renderer lives on the render thread.
class CyberScene : public QQuickItem {
  Q_OBJECT
  QML_ELEMENT
  Q_PROPERTY(QString home READ home WRITE setHome NOTIFY homeChanged FINAL)
  Q_PROPERTY(bool playing READ playing WRITE setPlaying NOTIFY playingChanged FINAL)
  Q_PROPERTY(bool flying READ flying WRITE setFlying NOTIFY flyingChanged FINAL)
  // In flight the mouse turns the view without a button held, and a crosshair in the middle of
  // the view (drawn by whoever shows the scene) is what points and clicks. False: a drag turns.
  Q_PROPERTY(bool mouseLook READ mouseLook WRITE setMouseLook NOTIFY mouseLookChanged FINAL)
  Q_PROPERTY(int maxFps READ maxFps WRITE setMaxFps NOTIFY maxFpsChanged FINAL)
  Q_PROPERTY(QColor accent READ accent WRITE setAccent NOTIFY paletteChanged FINAL)
  Q_PROPERTY(QColor accent2 READ accent2 WRITE setAccent2 NOTIFY paletteChanged FINAL)
  Q_PROPERTY(QColor background READ background WRITE setBackground NOTIFY paletteChanged FINAL)
  // The folder shown.
  Q_PROPERTY(QString path READ path NOTIFY pathChanged FINAL)
  Q_PROPERTY(bool busy READ busy NOTIFY busyChanged FINAL)
  Q_PROPERTY(bool failed READ failed NOTIFY failedChanged FINAL)
  // The tower or drawer under the cursor, and the one chosen with a click (name and a line about
  // it); empty strings for none.
  Q_PROPERTY(QString hoverName READ hoverName NOTIFY infoChanged FINAL)
  Q_PROPERTY(QString selectionName READ selectionName NOTIFY infoChanged FINAL)
  Q_PROPERTY(QString selectionDetail READ selectionDetail NOTIFY infoChanged FINAL)
  // The chosen thing is a file (a drawer), not a folder (a tower).
  Q_PROPERTY(bool selectionIsFile READ selectionIsFile NOTIFY infoChanged FINAL)

 public:
  explicit CyberScene(QQuickItem* parent = nullptr);
  ~CyberScene() override;

  QString home() const { return home_; }
  void setHome(const QString& home);
  bool playing() const { return playing_; }
  void setPlaying(bool playing);
  bool flying() const { return flying_; }
  void setFlying(bool flying);
  bool mouseLook() const { return mouseLook_; }
  void setMouseLook(bool on);
  int maxFps() const { return maxFps_; }
  void setMaxFps(int fps);
  QColor accent() const { return accent_; }
  void setAccent(const QColor& colour);
  QColor accent2() const { return accent2_; }
  void setAccent2(const QColor& colour);
  QColor background() const { return background_; }
  void setBackground(const QColor& colour);
  QString path() const { return city_.path; }
  bool busy() const { return busy_; }
  bool failed() const { return failed_; }
  QString hoverName() const { return hoverName_; }
  QString selectionName() const { return selectionName_; }
  QString selectionDetail() const { return selectionDetail_; }
  bool selectionIsFile() const {
    return look_.selectedDrawer >= 0 &&
           !city_.drawers[static_cast<size_t>(look_.selectedDrawer)].folder;
  }

  // The folder above, the `home` folder, and what Enter does (city.h: enterAction): go into the
  // folder of the chosen tower, else of the tower the cursor points at (or the one in the middle
  // of the view); on the core, open the chosen file.
  Q_INVOKABLE void goUp();
  Q_INVOKABLE void goHome();
  Q_INVOKABLE void activate();
  // Opens the chosen file with its program (the O key).
  Q_INVOKABLE void openChosen();

 signals:
  void homeChanged();
  void playingChanged();
  void flyingChanged();
  void maxFpsChanged();
  void mouseLookChanged();
  void paletteChanged();
  void pathChanged();
  void busyChanged();
  void failedChanged();
  void infoChanged();
  // Escape was pressed.
  void leaveRequested();
  // A file was handed to its program.
  void opened(const QString& path);

 protected:
  QSGNode* updatePaintNode(QSGNode* old, UpdatePaintNodeData*) override;
  void releaseResources() override;
  void itemChange(ItemChange change, const ItemChangeData& value) override;
  void keyPressEvent(QKeyEvent* event) override;
  void keyReleaseEvent(QKeyEvent* event) override;
  void focusOutEvent(QFocusEvent* event) override;
  void mousePressEvent(QMouseEvent* event) override;
  void mouseMoveEvent(QMouseEvent* event) override;
  void mouseReleaseEvent(QMouseEvent* event) override;
  void mouseDoubleClickEvent(QMouseEvent* event) override;
  void hoverMoveEvent(QHoverEvent* event) override;
  void hoverLeaveEvent(QHoverEvent* event) override;
  void wheelEvent(QWheelEvent* event) override;

 private:
  QString homePath() const;
  void updateTimer();
  void tick();
  void navigate(const QString& path);
  void load(const QString& path, bool refresh);
  void arrived(Listing listing, quint64 id, bool refresh);
  void apply(const Listing& listing, bool refresh);
  void setFailed(bool failed);
  void setBusy(bool busy);
  void updateInfo();
  Hit hitAt(const QPointF& point) const;
  void click(const QPointF& point);
  void pointAt(const QPointF& point);
  bool steeredByMouse() const { return flying_ && mouseLook_; }
  // The point that points: the middle of the view when the mouse steers, else `cursor`.
  QPointF aim(const QPointF& cursor) const;
  void steerWithMouse();
  void updateCursor();
  void open(int drawer);
  void enter(int tower);
  float aspect() const;
  void wantLabels();
  bool needStill() const;

  QString home_;
  bool playing_ = true;
  bool flying_ = false;
  bool mouseLook_ = true;
  int maxFps_ = 30;
  QColor accent_{51, 230, 255};
  QColor accent2_{255, 77, 204};
  QColor background_{3, 5, 13};
  bool busy_ = false;
  bool failed_ = false;
  QString hoverName_;
  QString selectionName_;
  QString selectionDetail_;

  City city_;
  Camera camera_;
  LabelAtlas atlas_;
  Look look_;
  std::shared_ptr<const Geometry> geometry_;
  quint64 revision_ = 0;
  bool geometryDirty_ = false;
  std::vector<AtlasUpdate> atlasUpdates_;
  bool atlasWhole_ = false;  // the next frame uploads all of the atlas
  float time_ = 0;
  float fade_ = 1;
  float fadeTarget_ = 0;

  QTimer tick_;
  QElapsedTimer clock_;
  qint64 lastTickNs_ = 0;
  QFileSystemWatcher watcher_;
  QTimer rescan_;
  bool stale_ = false;  // the folder changed while not playing
  bool started_ = false;
  int stillFrames_ = 0;  // drawn since the city last changed

  std::shared_ptr<std::atomic_bool> cancel_;
  quint64 scanId_ = 0;
  std::optional<Listing> pending_;

  HeldKeys keys_;
  QPointF hover_;  // where the cursor is, while hovering_
  bool hovering_ = false;
  QPointF pressed_;
  QPointF last_;
  bool dragging_ = false;
  bool skipClick_ = false;
  QPoint anchor_;          // where the cursor is held while the mouse steers (global)
  bool anchored_ = false;  // it is held there
  int inside_ = -1;        // the tower the camera was last seen inside of

  // Render thread.
  std::unique_ptr<SceneRenderer> renderer_;
  void* device_ = nullptr;
  QSGTexture* texture_ = nullptr;
  void* wrapped_ = nullptr;
  QSize wrappedSize_;
  bool renderFailed_ = false;
};

}  // namespace waku::cyberspace
