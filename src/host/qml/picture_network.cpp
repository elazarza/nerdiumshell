#include "host/qml/picture_network.h"

#include <QNetworkAccessManager>
#include <QNetworkDiskCache>
#include <QNetworkRequest>
#include <QUrl>
#include <chrono>
#include <utility>

namespace waku::host {
namespace {

bool isPicture(const QUrl& url) {
  static const QStringList kSuffixes{QStringLiteral(".png"),  QStringLiteral(".jpg"),
                                     QStringLiteral(".jpeg"), QStringLiteral(".webp"),
                                     QStringLiteral(".gif"),  QStringLiteral(".bmp"),
                                     QStringLiteral(".avif")};
  const QString path = url.path();
  for (const QString& suffix : kSuffixes) {
    if (path.endsWith(suffix, Qt::CaseInsensitive)) return true;
  }
  return false;
}

class PictureAccessManager : public QNetworkAccessManager {
 public:
  using QNetworkAccessManager::QNetworkAccessManager;

 protected:
  QNetworkReply* createRequest(Operation operation, const QNetworkRequest& original,
                               QIODevice* outgoing) override {
    QNetworkRequest request(original);
    if (operation == GetOperation && isPicture(request.url())) {
      request.setTransferTimeout(std::chrono::seconds(20));
    } else {
      request.setAttribute(QNetworkRequest::CacheLoadControlAttribute,
                           QNetworkRequest::AlwaysNetwork);
      request.setAttribute(QNetworkRequest::CacheSaveControlAttribute, false);
    }
    return QNetworkAccessManager::createRequest(operation, request, outgoing);
  }
};

}  // namespace

PictureNetwork::PictureNetwork(QString cacheDir, qint64 maxBytes)
    : cacheDir_(std::move(cacheDir)), maxBytes_(maxBytes) {}

QNetworkAccessManager* PictureNetwork::create(QObject* parent) {
  auto* manager = new PictureAccessManager(parent);
  auto* cache = new QNetworkDiskCache(manager);
  cache->setCacheDirectory(cacheDir_);
  cache->setMaximumCacheSize(maxBytes_);
  manager->setCache(cache);
  return manager;
}

}  // namespace waku::host
