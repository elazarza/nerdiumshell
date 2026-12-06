// Quickshell.Io's Socket and SocketServer over Windows named pipes: a server with a QML handler and
// a client Socket in the same engine exchange lines through SplitParser.
#include <gtest/gtest.h>

#include <QCoreApplication>
#include <QQmlComponent>
#include <QQmlEngine>
#include <QTest>
#include <QUuid>
#include <memory>

#include "features/quickshell_io/qml/qs_socket.h"

using namespace waku::quickshell_io;

TEST(QuickshellSocket, PipeNameMapsPaths) {
  EXPECT_EQ(QsSocket::pipeName(QStringLiteral("waku-test")),
            QStringLiteral(R"(\\.\pipe\waku-test)"));
  EXPECT_EQ(QsSocket::pipeName(QStringLiteral("/tmp/shell.sock")),
            QStringLiteral(R"(\\.\pipe\/tmp/shell.sock)"));
  EXPECT_EQ(QsSocket::pipeName(QStringLiteral(R"(\\.\pipe\given)")),
            QStringLiteral(R"(\\.\pipe\given)"));
  EXPECT_EQ(QsSocket::pipeName(QStringLiteral(R"(C:\run\x.sock)")),
            QStringLiteral(R"(\\.\pipe\C:/run/x.sock)"));
}

TEST(QuickshellSocket, ServerAndClientExchangeLines) {
  const QString path =
      QStringLiteral("waku-test-") + QUuid::createUuid().toString(QUuid::WithoutBraces);
  QQmlEngine engine;
  QQmlComponent component(&engine);
  component.setData(QStringLiteral(R"(
import QtQuick
import Quickshell.Io
Item {
    id: root
    property string path: "%1"
    property string serverGot: ""
    property string clientGot: ""
    property int handlers: 0
    SocketServer {
        active: true
        path: root.path
        handler: Socket {
            id: peer
            Component.onCompleted: root.handlers++
            parser: SplitParser {
                onRead: line => { root.serverGot = line; peer.write("pong:" + line + "\n"); peer.flush(); }
            }
        }
    }
    Socket {
        id: client
        objectName: "client"
        path: root.path
        parser: SplitParser { onRead: line => root.clientGot = line }
        onConnectedChanged: if (connected) { write("ping\n"); flush(); }
    }
    function go() { client.connected = true }
}
)")
                        .arg(path)
                        .toUtf8(),
                    QUrl(QStringLiteral("file:///socket.qml")));
  ASSERT_FALSE(component.isError()) << qPrintable(component.errorString());
  std::unique_ptr<QObject> root(component.create());
  ASSERT_NE(root, nullptr);
  QMetaObject::invokeMethod(root.get(), "go");
  EXPECT_TRUE(
      QTest::qWaitFor([&] { return root->property("clientGot").toString() == "pong:ping"; }, 10000))
      << qPrintable(root->property("clientGot").toString());
  EXPECT_EQ(root->property("serverGot").toString(), QStringLiteral("ping"));
  EXPECT_EQ(root->property("handlers").toInt(), 1);

  auto* client = root->findChild<QsSocket*>(QStringLiteral("client"));
  ASSERT_NE(client, nullptr);
  client->setConnected(false);
  EXPECT_TRUE(QTest::qWaitFor([&] { return !client->connected(); }, 5000));
}

TEST(QuickshellSocket, ConnectingToNothingStaysDisconnectedAndReportsAnError) {
  QsSocket socket;
  int errors = 0;
  QObject::connect(&socket, &QsSocket::error, [&](int) { ++errors; });
  socket.setPath(QStringLiteral("waku-test-nobody-") +
                 QUuid::createUuid().toString(QUuid::WithoutBraces));
  socket.setConnected(true);
  EXPECT_TRUE(QTest::qWaitFor([&] { return errors > 0; }, 5000));
  EXPECT_FALSE(socket.connected());
}
