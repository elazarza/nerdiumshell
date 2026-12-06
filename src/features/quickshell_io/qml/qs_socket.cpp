#include "features/quickshell_io/qml/qs_socket.h"

#include <QQmlContext>
#include <QQmlEngine>

namespace waku::quickshell_io {

namespace {

constexpr auto kPipePrefix = R"(\\.\pipe\)";

}  // namespace

QString QsSocket::pipeName(const QString& path) {
  if (path.startsWith(QLatin1StringView(kPipePrefix), Qt::CaseInsensitive)) return path;
  // A backslash ends a pipe name's path part; a Unix path keeps its slashes, which pipes allow.
  QString name = path;
  name.replace(QLatin1Char('\\'), QLatin1Char('/'));
  return QLatin1StringView(kPipePrefix) + name;
}

QsSocket::QsSocket(QObject* parent) : QObject(parent) {}

QsSocket::~QsSocket() { detach(); }

bool QsSocket::connected() const {
  return socket_ && socket_->state() == QLocalSocket::ConnectedState;
}

void QsSocket::setConnected(bool connected) {
  target_ = connected;
  if (connected) {
    if (socket_ || path_.isEmpty()) return;
    auto* socket = new QLocalSocket(this);
    attach(socket);
    socket->connectToServer(pipeName(path_));
  } else if (socket_) {
    socket_->disconnectFromServer();
  }
}

void QsSocket::setPath(const QString& path) {
  if (path == path_) return;
  path_ = path;
  emit pathChanged();
  if (target_ && !socket_) setConnected(true);
}

void QsSocket::setParser(DataStreamParser* parser) {
  if (parser == parser_) return;
  parser_ = parser;
  emit parserChanged();
}

void QsSocket::write(const QString& data) {
  if (connected()) socket_->write(data.toUtf8());
}

void QsSocket::flush() {
  if (connected()) socket_->flush();
}

void QsSocket::adopt(QLocalSocket* socket) {
  socket->setParent(this);
  target_ = true;
  attach(socket);
  emit connectionStateChanged();
}

void QsSocket::attach(QLocalSocket* socket) {
  detach();
  socket_ = socket;
  connect(socket, &QLocalSocket::connected, this, &QsSocket::connectionStateChanged);
  connect(socket, &QLocalSocket::readyRead, this, &QsSocket::onReadyRead);
  connect(socket, &QLocalSocket::errorOccurred, this,
          [this](QLocalSocket::LocalSocketError e) { emit error(static_cast<int>(e)); });
  connect(socket, &QLocalSocket::disconnected, this, [this, socket] {
    if (parser_) parser_->streamEnded();
    if (socket_ == socket) socket_.clear();
    socket->deleteLater();
    emit connectionStateChanged();
  });
  // A failed connect never reaches `connected`: drop the socket so a later request retries.
  connect(socket, &QLocalSocket::stateChanged, this,
          [this, socket](QLocalSocket::LocalSocketState s) {
            if (s == QLocalSocket::UnconnectedState && socket_ == socket) {
              socket_.clear();
              socket->deleteLater();
              emit connectionStateChanged();
            }
          });
  if (parser_) parser_->reset();
}

void QsSocket::detach() {
  if (!socket_) return;
  QLocalSocket* socket = socket_;
  socket_.clear();
  socket->disconnect(this);
  socket->abort();
  socket->deleteLater();
}

void QsSocket::onReadyRead() {
  if (!socket_) return;
  const QByteArray bytes = socket_->readAll();
  if (parser_ && !bytes.isEmpty()) parser_->feed(bytes);
}

// ---- SocketServer ----

QsSocketServer::QsSocketServer(QObject* parent) : QObject(parent) {}

QsSocketServer::~QsSocketServer() { stop(); }

void QsSocketServer::setActive(bool active) {
  if (active == active_) return;
  active_ = active;
  emit activeStatusChanged();
  if (!complete_) return;
  if (active_) {
    start();
  } else {
    stop();
  }
}

void QsSocketServer::setPath(const QString& path) {
  if (path == path_) return;
  path_ = path;
  emit pathChanged();
  if (complete_ && active_ && !server_) start();
}

void QsSocketServer::setHandler(QQmlComponent* handler) {
  if (handler == handler_) return;
  handler_ = handler;
  emit handlerChanged();
}

void QsSocketServer::componentComplete() {
  complete_ = true;
  if (active_) start();
}

void QsSocketServer::start() {
  if (server_ || path_.isEmpty()) return;
  server_ = new QLocalServer(this);
  // The pipe is the current user's: no other account connects to a shell's socket.
  server_->setSocketOptions(QLocalServer::UserAccessOption);
  connect(server_, &QLocalServer::newConnection, this, &QsSocketServer::onNewConnection);
  if (!server_->listen(QsSocket::pipeName(path_))) {
    qWarning("SocketServer: cannot listen on %s: %s", qPrintable(path_),
             qPrintable(server_->errorString()));
    server_->deleteLater();
    server_ = nullptr;
  }
}

void QsSocketServer::stop() {
  if (!server_) return;
  server_->close();
  // The handler sockets are children of this server object: close them with it.
  const auto sockets = findChildren<QsSocket*>(Qt::FindDirectChildrenOnly);
  for (QsSocket* s : sockets) s->deleteLater();
  server_->deleteLater();
  server_ = nullptr;
}

void QsSocketServer::onNewConnection() {
  while (server_ && server_->hasPendingConnections()) {
    QLocalSocket* connection = server_->nextPendingConnection();
    if (!handler_) {
      connection->disconnectFromServer();
      connection->deleteLater();
      continue;
    }
    QQmlContext* context = handler_->creationContext();
    if (!context) context = qmlContext(this);
    QObject* object = handler_->beginCreate(context);
    auto* socket = qobject_cast<QsSocket*>(object);
    if (!socket) {
      qWarning("SocketServer: the handler must create a Socket");
      delete object;
      connection->disconnectFromServer();
      connection->deleteLater();
      continue;
    }
    socket->setParent(this);
    handler_->completeCreate();
    socket->adopt(connection);
    // `connected = false` from QML, or the peer leaving, ends the socket's life.
    connect(socket, &QsSocket::connectionStateChanged, socket, [socket] {
      if (!socket->connected()) socket->deleteLater();
    });
  }
}

}  // namespace waku::quickshell_io
