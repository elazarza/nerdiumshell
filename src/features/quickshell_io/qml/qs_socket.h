#pragma once

#include <QtQml/qqmlregistration.h>

#include <QLocalServer>
#include <QLocalSocket>
#include <QObject>
#include <QPointer>
#include <QQmlComponent>
#include <QQmlParserStatus>

#include "features/quickshell_io/qml/data_stream_parsers.h"

namespace waku::quickshell_io {

// Quickshell.Io's Socket: a local stream socket. On Windows `path` is a named pipe: a bare name
// or a Unix-style path becomes \\.\pipe\<path>, a full \\.\pipe\ name is used as is, so the same
// QML talks to a waku SocketServer or to any program that serves a pipe.
//
// Setting `connected` asks for a state; the property follows the socket once it gets there.
// Incoming bytes go to `parser` (a SplitParser or StdioCollector), as with a Process's stdout.
// write() queues text (UTF-8); flush() sends it.
class QsSocket : public QObject {
  Q_OBJECT
  QML_NAMED_ELEMENT(Socket)
  Q_PROPERTY(bool connected READ connected WRITE setConnected NOTIFY connectionStateChanged FINAL)
  Q_PROPERTY(QString path READ path WRITE setPath NOTIFY pathChanged FINAL)
  Q_PROPERTY(waku::quickshell_io::DataStreamParser* parser READ parser WRITE setParser NOTIFY
                 parserChanged FINAL)

 public:
  explicit QsSocket(QObject* parent = nullptr);
  ~QsSocket() override;

  bool connected() const;
  void setConnected(bool connected);
  QString path() const { return path_; }
  void setPath(const QString& path);
  DataStreamParser* parser() const { return parser_; }
  void setParser(DataStreamParser* parser);

  Q_INVOKABLE void write(const QString& data);
  Q_INVOKABLE void flush();

  // SocketServer hands an accepted connection over; the socket takes ownership.
  void adopt(QLocalSocket* socket);

  // The pipe name QLocalSocket and QLocalServer use for a Quickshell path.
  static QString pipeName(const QString& path);

 signals:
  void connectionStateChanged();
  void pathChanged();
  void parserChanged();
  // QLocalSocket::LocalSocketError as an int.
  void error(int error);

 private:
  void attach(QLocalSocket* socket);
  void detach();
  void onReadyRead();

  QString path_;
  bool target_ = false;
  QPointer<QLocalSocket> socket_;
  QPointer<DataStreamParser> parser_;
};

// Quickshell.Io's SocketServer: listens on a named pipe and creates one `handler` Socket per
// connection (the handler must be a Socket and should not set `path` or `connected`). Setting
// `connected = false` on such a socket closes and deletes it. `active: false` closes every
// connection.
class QsSocketServer : public QObject, public QQmlParserStatus {
  Q_OBJECT
  Q_INTERFACES(QQmlParserStatus)
  QML_NAMED_ELEMENT(SocketServer)
  Q_PROPERTY(bool active READ active WRITE setActive NOTIFY activeStatusChanged FINAL)
  Q_PROPERTY(QString path READ path WRITE setPath NOTIFY pathChanged FINAL)
  Q_PROPERTY(QQmlComponent* handler READ handler WRITE setHandler NOTIFY handlerChanged FINAL)

 public:
  explicit QsSocketServer(QObject* parent = nullptr);
  ~QsSocketServer() override;

  bool active() const { return active_; }
  void setActive(bool active);
  QString path() const { return path_; }
  void setPath(const QString& path);
  QQmlComponent* handler() const { return handler_; }
  void setHandler(QQmlComponent* handler);

  void classBegin() override {}
  void componentComplete() override;

 signals:
  void activeStatusChanged();
  void pathChanged();
  void handlerChanged();

 private:
  void start();
  void stop();
  void onNewConnection();

  bool active_ = false;
  bool complete_ = false;
  QString path_;
  QPointer<QQmlComponent> handler_;
  QLocalServer* server_ = nullptr;
};

}  // namespace waku::quickshell_io
