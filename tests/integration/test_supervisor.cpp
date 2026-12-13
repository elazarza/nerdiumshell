// waku.exe --supervise: the restart rules and the child's command line (pure; nothing starts).
#include <gtest/gtest.h>

#include "app/waku/supervisor.h"

using namespace waku::app;

TEST(SupervisorTest, OnlyTheFlagAsksForASupervisor) {
  EXPECT_FALSE(wantsSupervisor({}));
  EXPECT_FALSE(wantsSupervisor({QStringLiteral("--config-home"), QStringLiteral("C:\\cfg")}));
  EXPECT_TRUE(wantsSupervisor({QStringLiteral("--log-file"), QStringLiteral("x.log"),
                               QStringLiteral("--supervise")}));
}

TEST(SupervisorTest, TheChildGetsEveryArgumentButTheFlag) {
  EXPECT_EQ(childArguments({QStringLiteral("--supervise"), QStringLiteral("--config-home"),
                            QStringLiteral("C:\\cfg"), QStringLiteral("--supervise")}),
            (QStringList{QStringLiteral("--config-home"), QStringLiteral("C:\\cfg")}));
}

// The rules of CommandLineToArgvW: spaces and quotes are quoted, backslashes double only before a
// quote.
TEST(SupervisorTest, ArgumentsAreQuotedForCreateProcess) {
  EXPECT_EQ(quoteArgument(QStringLiteral("plain")), QStringLiteral("plain"));
  EXPECT_EQ(quoteArgument(QString()), QStringLiteral("\"\""));
  EXPECT_EQ(quoteArgument(QStringLiteral("C:\\Program Files\\waku.exe")),
            QStringLiteral("\"C:\\Program Files\\waku.exe\""));
  EXPECT_EQ(quoteArgument(QStringLiteral("C:\\dir with space\\")),
            QStringLiteral("\"C:\\dir with space\\\\\""));
  EXPECT_EQ(quoteArgument(QStringLiteral("say \"hi\"")), QStringLiteral("\"say \\\"hi\\\"\""));
  EXPECT_EQ(commandLine(QStringLiteral("C:\\a b\\waku.exe"),
                        {QStringLiteral("--config-home"), QStringLiteral("C:\\x y")}),
            QStringLiteral("\"C:\\a b\\waku.exe\" --config-home \"C:\\x y\""));
}

TEST(SupervisorTest, AQuitOrARefusedStartEndsTheWatch) {
  RestartPolicy policy;
  EXPECT_EQ(policy.afterExit(0, 1000, 900).next, Next::Stop);  // wakuc quit, the menu's Quit
  EXPECT_EQ(policy.afterExit(1, 2000, 800).next, Next::Stop);  // already running
}

// taskkill /f ends a process with 1, Stop-Process and Task Manager with ~0: a bar killed after it
// ran a while is started again.
TEST(SupervisorTest, AKillIsACrashEvenWithExitCodeOne) {
  RestartPolicy policy;
  EXPECT_EQ(policy.afterExit(1, 60'000, 60'000).next, Next::Restart);
  EXPECT_EQ(policy.afterExit(0xFFFFFFFF, 400'000, 300'000).next, Next::Restart);
}

TEST(SupervisorTest, ACrashRestartsWithAGrowingPause) {
  RestartPolicy policy;
  const Decision first = policy.afterExit(0xC0000005, 10'000, 10'000);
  EXPECT_EQ(first.next, Next::Restart);
  EXPECT_EQ(first.delayMs, 1000);
  const Decision second = policy.afterExit(0xC0000409, 20'000, 9'000);
  EXPECT_EQ(second.next, Next::Restart);
  EXPECT_EQ(second.delayMs, 2000);
}

TEST(SupervisorTest, ThreeCrashesInTwoMinutesGiveUp) {
  RestartPolicy policy;
  EXPECT_EQ(policy.afterExit(0xFFFFFFFF, 0, 5'000).next, Next::Restart);
  EXPECT_EQ(policy.afterExit(0xFFFFFFFF, 60'000, 5'000).next, Next::Restart);
  EXPECT_EQ(policy.afterExit(0xFFFFFFFF, 119'000, 5'000).next, Next::GiveUp);
}

TEST(SupervisorTest, CrashesFarApartKeepRestarting) {
  RestartPolicy policy;
  for (qint64 at = 0; at < 10 * 200'000; at += 200'000) {
    const Decision decision = policy.afterExit(0xC0000005, at, 150'000);
    EXPECT_EQ(decision.next, Next::Restart);
    EXPECT_EQ(decision.delayMs, 1000);
  }
}

TEST(SupervisorTest, ExitCodesReadAsHex) {
  EXPECT_EQ(exitCodeText(0xC0000005), QStringLiteral("0xC0000005"));
  EXPECT_EQ(exitCodeText(0), QStringLiteral("0"));
  EXPECT_EQ(exitCodeText(1), QStringLiteral("1"));
}
