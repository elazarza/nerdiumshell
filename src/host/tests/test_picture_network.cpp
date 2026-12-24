// PictureNetwork: pictures are kept on disk, other requests are not. A local server counts the
// requests; the cache lives in a QTemporaryDir.
#include <gtest/gtest.h>

#include <QHostAddress>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QSignalSpy>
#include <QTcpServer>
#include <QTcpSocket>
#include <QTemporaryDir>
#include <QUrl>
#include <memory>

#include "host/qml/picture_network.h"

using namespace waku::host;

namespace {

// Answers every request with "data" that may be cached for a year.
class Server : public QTcpServer {
 public:
  Server() {
    listen(QHostAddress::LocalHost);
    connect(this, &QTcpServer::newConnection, this, [this] {
      QTcpSocket* socket = nextPendingConnection();
      connect(socket, &QTcpSocket::readyRead, socket, [this, socket] {
        if (!socket->readAll().contains("\r\n\r\n")) return;
        ++hits;
        socket->write(
            "HTTP/1.1 200 OK\r\nContent-Length: 4\r\nConnection: close\r\n"
            "Cache-Control: public, max-age=31536000, immutable\r\n\r\ndata");
        socket->disconnectFromHost();
      });
    });
  }
  QUrl url(const QString& path) const {
    return QUrl(QStringLiteral("http://127.0.0.1:%1/%2").arg(serverPort()).arg(path));
  }
  int hits = 0;
};

// One request through a manager of its own, as a restarted shell would make it.
QByteArray fetch(PictureNetwork& network, const QUrl& url) {
  const std::unique_ptr<QNetworkAccessManager> manager(network.create(nullptr));
  const std::unique_ptr<QNetworkReply> reply(manager->get(QNetworkRequest(url)));
  QSignalSpy finished(reply.get(), &QNetworkReply::finished);
  if (!reply->isFinished()) finished.wait(10000);
  return reply->error() == QNetworkReply::NoError ? reply->readAll() : QByteArray();
}

}  // namespace

TEST(PictureNetwork, KeepsPicturesOnDisk) {
  const QTemporaryDir dir;
  Server server;
  PictureNetwork network(dir.filePath(QStringLiteral("pictures")));
  const QUrl picture = server.url(QStringLiteral("a/480.webp"));
  EXPECT_EQ(fetch(network, picture), "data");
  EXPECT_EQ(server.hits, 1);
  server.close();
  EXPECT_EQ(fetch(network, picture), "data");
  EXPECT_EQ(server.hits, 1);
}

TEST(PictureNetwork, LeavesOtherRequestsAlone) {
  const QTemporaryDir dir;
  Server server;
  PictureNetwork network(dir.filePath(QStringLiteral("pictures")));
  const QUrl data = server.url(QStringLiteral("weather.json"));
  EXPECT_EQ(fetch(network, data), "data");
  EXPECT_EQ(fetch(network, data), "data");
  EXPECT_EQ(server.hits, 2);
}
