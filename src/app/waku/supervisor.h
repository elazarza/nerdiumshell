#pragma once

// waku.exe --supervise: a watchdog for the bar. The supervising process starts waku.exe again
// with the same arguments (without --supervise) and waits for it. A quit ends the watch; a crash
// starts the bar again after a short pause; three crashes within two minutes give up and put the
// Windows taskbar back (waku.exe --recover-taskbar), so a bar that keeps failing never leaves the
// desktop without a taskbar. The supervising process builds no application and loads no QML.
// The rules and the command line are here (header only, pure, tested in
// tests/integration/test_supervisor.cpp); the Win32 loop is in main.cpp.

#include <QString>
#include <QStringList>
#include <deque>

namespace waku::app {

inline const QString kSuperviseFlag = QStringLiteral("--supervise");

// `arguments`: the command line without the program.
inline bool wantsSupervisor(const QStringList& arguments) {
  return arguments.contains(kSuperviseFlag);
}

inline QStringList childArguments(QStringList arguments) {
  arguments.removeAll(kSuperviseFlag);
  return arguments;
}

// One argument quoted the way CommandLineToArgvW reads it back.
inline QString quoteArgument(const QString& argument) {
  if (!argument.isEmpty() && !argument.contains(QLatin1Char(' ')) &&
      !argument.contains(QLatin1Char('\t')) && !argument.contains(QLatin1Char('"'))) {
    return argument;
  }
  QString quoted = QStringLiteral("\"");
  int backslashes = 0;
  for (const QChar c : argument) {
    if (c == QLatin1Char('\\')) {
      ++backslashes;
      continue;
    }
    if (c == QLatin1Char('"')) {
      quoted += QString(backslashes * 2 + 1, QLatin1Char('\\'));
    } else {
      quoted += QString(backslashes, QLatin1Char('\\'));
    }
    backslashes = 0;
    quoted += c;
  }
  quoted += QString(backslashes * 2, QLatin1Char('\\'));
  quoted += QLatin1Char('"');
  return quoted;
}

inline QString commandLine(const QString& program, const QStringList& arguments) {
  QString line = quoteArgument(program);
  for (const QString& argument : arguments) line += QLatin1Char(' ') + quoteArgument(argument);
  return line;
}

inline QString exitCodeText(unsigned long code) {
  if (code <= 255) return QString::number(code);
  return QString::asprintf("0x%08lX", code);
}

enum class Next { Stop, Restart, GiveUp };

struct Decision {
  Next next = Next::Stop;
  int delayMs = 0;
  QString reason;
};

class RestartPolicy {
 public:
  static constexpr qint64 kWindowMs = 120'000;
  static constexpr int kMaxCrashes = 3;
  // A bar that refuses to start (one already runs for this config home) exits 1 within seconds.
  // `taskkill /f` also ends a process with 1, so a later 1 is a kill like any other.
  static constexpr qint64 kRefusalMs = 15'000;

  // What to do after the bar exited with `exitCode` at `nowMs` (a monotonic clock), `ranMs` after
  // it started. 0: it quit (wakuc quit, the menu). 1 soon after the start: it refused to start.
  // Anything else is a crash or a kill (Task Manager and Stop-Process end it with 1 or ~0).
  Decision afterExit(unsigned long exitCode, qint64 nowMs, qint64 ranMs) {
    if (exitCode == 0) return {Next::Stop, 0, QStringLiteral("quit")};
    if (exitCode == 1 && ranMs < kRefusalMs) {
      return {Next::Stop, 0, QStringLiteral("did not start (already running?)")};
    }
    crashes_.push_back(nowMs);
    while (!crashes_.empty() && nowMs - crashes_.front() >= kWindowMs) crashes_.pop_front();
    const int recent = static_cast<int>(crashes_.size());
    if (recent >= kMaxCrashes) {
      return {Next::GiveUp, 0,
              QStringLiteral("%1 crashes within %2 s").arg(recent).arg(kWindowMs / 1000)};
    }
    return {Next::Restart, 1000 * recent, QStringLiteral("crashed")};
  }

 private:
  std::deque<qint64> crashes_;
};

}  // namespace waku::app
