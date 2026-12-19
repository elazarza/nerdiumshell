#include "features/taskbar/pin_store.h"

#include <QDebug>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <algorithm>

#include "kernel/qt/app_data.h"
#include "kernel/qt/file_write.h"

namespace waku::taskbar {

PinStore::PinStore(QString filePath, QObject* parent)
    : QObject(parent), filePath_(std::move(filePath)) {}

QString PinStore::defaultFile() {
  return QDir(waku::kernel::appDataDir()).filePath(QStringLiteral("taskbar_pinned.json"));
}

qint64 PinStore::fileStamp() const {
  const QFileInfo info(filePath_);
  return info.exists() ? info.lastModified().toMSecsSinceEpoch() : -1;
}

void PinStore::load() {
  const qint64 stamp = fileStamp();
  if (stamp == stamp_ && stamp_ != -1 && !unreadable_) return;
  if (stamp < 0) {
    apps_.clear();
    order_.clear();
    stamp_ = -1;
    unreadable_ = false;
    return;
  }

  QFile file(filePath_);
  if (!file.open(QIODevice::ReadOnly)) {
    // Held by another program: keep what was loaded before and try again on the next load.
    if (!unreadable_) {
      qWarning().noquote() << "Taskbar: cannot read pinned apps yet:" << file.errorString();
    }
    unreadable_ = true;
    stamp_ = -1;
    return;
  }
  const QByteArray bytes = file.readAll();
  file.close();
  apps_.clear();
  order_.clear();
  stamp_ = stamp;
  unreadable_ = false;
  QJsonParseError error;
  const QJsonDocument document = QJsonDocument::fromJson(bytes, &error);
  if (error.error != QJsonParseError::NoError || !document.isObject()) {
    const QString bad = filePath_ + QStringLiteral(".bad");
    QFile::remove(bad);
    QFile::copy(filePath_, bad);
    qWarning().noquote() << "Taskbar: could not load pinned apps (" << error.errorString()
                         << "); the file is kept as" << bad;
    return;
  }
  const QJsonObject root = document.object();
  const QJsonObject apps = root.value(QStringLiteral("pinned_apps")).toObject();
  for (auto it = apps.begin(); it != apps.end(); ++it) apps_[it.key()] = it.value().toObject();
  for (const QJsonValue& id : root.value(QStringLiteral("pinned_order")).toArray()) {
    if (id.isString()) order_ << id.toString();
  }
}

void PinStore::save() {
  if (unreadable_) {
    qWarning().noquote() << "Taskbar: pinned apps not saved, the file could not be read yet";
    return;
  }
  QJsonObject apps;
  for (const auto& [id, metadata] : apps_) apps[id] = metadata;
  QJsonArray order;
  for (const QString& id : order_) order.append(id);
  const QJsonObject root{{QStringLiteral("pinned_apps"), apps},
                         {QStringLiteral("pinned_order"), order}};
  // Atomic: a crash mid-write must not leave a truncated pin file behind.
  const kernel::FileWriteResult written =
      kernel::writeFileAtomic(filePath_, QJsonDocument(root).toJson(QJsonDocument::Indented));
  if (!written) {
    qWarning().noquote() << "Taskbar: error saving pinned apps:" << written.message;
    return;
  }
  stamp_ = fileStamp();
}

QString PinStore::text(const QString& uniqueId, const char* key) const {
  const auto found = apps_.find(uniqueId);
  return found == apps_.end() ? QString() : found->second.value(QLatin1String(key)).toString();
}

void PinStore::pin(const QString& uniqueId, const QJsonObject& metadata, int position) {
  if (unreadable_) {
    qWarning().noquote() << "Taskbar: cannot pin yet, the pinned apps file could not be read";
    return;
  }
  apps_[uniqueId] = metadata;
  if (order_.contains(uniqueId)) {
    // Already in the order: move it to the requested position.
    if (position >= 0) {
      order_.removeAll(uniqueId);
      order_.insert(std::clamp(position, 0, static_cast<int>(order_.size())), uniqueId);
    }
  } else if (position >= 0) {
    order_.insert(std::clamp(position, 0, static_cast<int>(order_.size())), uniqueId);
  } else {
    order_.append(uniqueId);
  }
  save();
  emit pinnedAppsChanged(QStringLiteral("pin"), uniqueId);
}

bool PinStore::unpin(const QString& uniqueId) {
  if (unreadable_ || !contains(uniqueId)) return false;
  apps_.erase(uniqueId);
  order_.removeAll(uniqueId);
  save();
  emit pinnedAppsChanged(QStringLiteral("unpin"), uniqueId);
  return true;
}

void PinStore::updateOrder(const QStringList& newOrder) {
  if (unreadable_ || newOrder == order_) return;
  order_ = newOrder;
  save();
  emit pinnedAppsChanged(QStringLiteral("reorder"), QString());
}

}  // namespace waku::taskbar
