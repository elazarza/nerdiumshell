#pragma once

#include <QQmlNetworkAccessManagerFactory>
#include <QString>

namespace waku::host {

// The network access of the QML engine, with a disk cache for pictures:
//
//     Image { source: "https://example.org/preview.webp" }
//
// A picture (a GET for .png, .jpg, .jpeg, .webp, .gif, .bmp or .avif) is kept on disk as long as
// its server allows and shown from there the next time, also without a network; it gives up after
// 20 seconds without data. The folder never holds more than `maxBytes`; the oldest files go first.
// Every other request of the engine (XMLHttpRequest, QML files) behaves as without this class and
// is never written to disk.
//
// Threads: create() is called on each engine thread that loads something and only reads the two
// members. Must outlive the engine it is set on, which does not own it.
class PictureNetwork : public QQmlNetworkAccessManagerFactory {
 public:
  explicit PictureNetwork(QString cacheDir, qint64 maxBytes = 100LL * 1024 * 1024);

  QNetworkAccessManager* create(QObject* parent) override;

 private:
  QString cacheDir_;
  qint64 maxBytes_;
};

}  // namespace waku::host
