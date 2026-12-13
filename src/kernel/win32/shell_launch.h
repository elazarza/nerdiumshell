#pragma once

#include <QProcessEnvironment>
#include <QString>
#include <QStringList>

class QProcess;

namespace waku::kernel {

// utils/shell_utils.shell_open: ShellExecuteW ("open") on a detached thread so a slow launch never
// blocks the GUI thread. Returns at once; failures are logged.
void shellOpen(const QString& file, const QString& parameters = QString());

// ShellExecuteEx with the "runas" verb (UAC prompt) on a detached thread. Returns at once: the call
// blocks until the prompt is answered and pumps window messages meanwhile, which on the GUI thread
// lets the caller's own windows close under it. Failures (including a declined prompt) are logged.
// `parameters` is a Windows command line tail. waku extension for apps and `execDetached`.
void shellRunElevated(const QString& file, const QString& parameters = QString(),
                      const QString& workingDirectory = QString());

// Makes `process` start without a console window (CREATE_NO_WINDOW). Call before start().
void hideConsole(QProcess& process);

// Fire-and-forget `program args` without a console window and with stdout and stderr discarded.
// `nativeArgs`, when not empty, is passed to CreateProcess verbatim (QProcess::setNativeArguments).
// `environment`, when not null, is the environment of the new process (default: ours).
bool startDetachedHidden(const QString& program, const QStringList& args,
                         const QString& nativeArgs = QString(),
                         const QProcessEnvironment* environment = nullptr);

// Fire-and-forget `cmd.exe /c "<commandLine>"` without a console window (Python's shell=True
// path). The outer quotes keep cmd from stripping the first and last quote of a command that
// starts with one. Failures are logged.
bool launchHiddenShell(const QString& commandLine);

// Opens the Start menu as a tap of the Windows key does, with SendInput. The tap carries no scan
// code: keyboard hooks that swallow the physical Windows key (remote-desktop and VM windows, key
// remappers) let a synthesized one through, and Ctrl+Esc, the other way in, does nothing while
// the Windows taskbar is hidden. False when the input could not be sent (a desktop that blocks
// it, such as an elevated window in front).
bool pressStartKey();

// Opens the Start menu on the monitor under the cursor (the screen whose Start button was just
// clicked), or closes it when it is open. Windows ties Start to a monitor only through the taskbar
// you click, and a bar that hides the taskbar leaves it on the primary monitor; this asks the
// shell's immersive launcher (undocumented COM in Explorer, CLSID_ImmersiveShell, the calls
// ExplorerPatcher and Open-Shell make) to connect to that monitor first. When that interface is
// not there (another Windows build), it falls back to pressStartKey(). GUI thread (an STA).
bool openStartMenuHere();

}  // namespace waku::kernel
