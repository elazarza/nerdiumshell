#include "kernel/win32/shell_launch.h"

#include <windows.h>
#include <servprov.h>
#include <shellapi.h>
#include <wrl/client.h>

#include <QDebug>
#include <QDir>
#include <QProcess>
#include <string>
#include <thread>

#include "kernel/win32/com_scope.h"

namespace waku::kernel {

void shellOpen(const QString& file, const QString& parameters) {
  const std::wstring target = file.toStdWString();
  const std::wstring args = parameters.toStdWString();
  std::thread([target, args] {
    const ComScope com(ComApartment::SingleThreaded, true);
    const auto result = reinterpret_cast<INT_PTR>(
        ShellExecuteW(nullptr, L"open", target.c_str(), args.empty() ? nullptr : args.c_str(),
                      nullptr, SW_SHOWNORMAL));
    if (result <= 32)
      qWarning().noquote() << "ShellExecute failed for" << QString::fromStdWString(target);
  }).detach();
}

void shellRunElevated(const QString& file, const QString& parameters,
                      const QString& workingDirectory) {
  const std::wstring target = QDir::toNativeSeparators(file).toStdWString();
  const std::wstring args = parameters.toStdWString();
  const std::wstring directory = QDir::toNativeSeparators(workingDirectory).toStdWString();
  std::thread([target, args, directory] {
    const ComScope com(ComApartment::SingleThreaded, true);
    SHELLEXECUTEINFOW info = {};
    info.cbSize = sizeof(info);
    info.fMask = SEE_MASK_FLAG_NO_UI | SEE_MASK_NOASYNC;
    info.lpVerb = L"runas";
    info.lpFile = target.c_str();
    info.lpParameters = args.empty() ? nullptr : args.c_str();
    info.lpDirectory = directory.empty() ? nullptr : directory.c_str();
    info.nShow = SW_SHOWNORMAL;
    if (!ShellExecuteExW(&info))
      qWarning().noquote() << "Elevated start failed or declined for"
                           << QString::fromStdWString(target) << "error" << GetLastError();
  }).detach();
}

void hideConsole(QProcess& process) {
  process.setCreateProcessArgumentsModifier(
      [](QProcess::CreateProcessArguments* args) { args->flags |= CREATE_NO_WINDOW; });
}

bool startDetachedHidden(const QString& program, const QStringList& args, const QString& nativeArgs,
                         const QProcessEnvironment* environment) {
  QProcess process;
  hideConsole(process);
  if (environment != nullptr) process.setProcessEnvironment(*environment);
  process.setProgram(program);
  process.setArguments(args);
  if (!nativeArgs.isEmpty()) process.setNativeArguments(nativeArgs);
  process.setStandardOutputFile(QProcess::nullDevice());
  process.setStandardErrorFile(QProcess::nullDevice());
  return process.startDetached();
}

bool launchHiddenShell(const QString& commandLine) {
  const bool ok = startDetachedHidden(QStringLiteral("cmd.exe"), {},
                                      QStringLiteral("/c \"") + commandLine + QStringLiteral("\""));
  if (!ok) qWarning().noquote() << "Failed to run" << commandLine;
  return ok;
}

namespace {

// Explorer's immersive shell and two of its services. Undocumented: the slots are the ones this
// code calls, in vtable order, with the others as placeholders (from ExplorerPatcher's StartMenu.h;
// verified on build 26200).
constexpr CLSID kClsidImmersiveShell = {
    0xc2f03a33, 0x21f5, 0x47fa, {0xb4, 0xbb, 0x15, 0x63, 0x62, 0xa2, 0xf2, 0x39}};
constexpr GUID kSidMonitorService = {
    0x47094e3a, 0x0cf2, 0x430f, {0x80, 0x6f, 0xcf, 0x9e, 0x4f, 0x0f, 0x12, 0xdd}};
constexpr GUID kSidLauncher = {
    0x6f86e01c, 0xc649, 0x4d61, {0xbe, 0x23, 0xf1, 0x32, 0x2d, 0xde, 0xca, 0x9d}};

MIDL_INTERFACE("4D4C1E64-E410-4FAA-BAFA-59CA069BFEC2")
IImmersiveMonitorService : public IUnknown {
 public:
  virtual HRESULT STDMETHODCALLTYPE GetCount() = 0;
  virtual HRESULT STDMETHODCALLTYPE GetConnectedCount() = 0;
  virtual HRESULT STDMETHODCALLTYPE GetAt() = 0;
  virtual HRESULT STDMETHODCALLTYPE GetFromHandle(HMONITOR monitor, IUnknown * *immersive) = 0;
};

MIDL_INTERFACE("D8D60399-A0F1-F987-5551-321FD1B49864")
IImmersiveLauncher10RS : public IUnknown {
 public:
  virtual HRESULT STDMETHODCALLTYPE ShowStartView(int method, int flags) = 0;
  virtual HRESULT STDMETHODCALLTYPE Dismiss() = 0;
  virtual HRESULT STDMETHODCALLTYPE Unknown5() = 0;
  virtual HRESULT STDMETHODCALLTYPE Unknown6() = 0;
  virtual HRESULT STDMETHODCALLTYPE IsVisible(BOOL * visible) = 0;
  virtual HRESULT STDMETHODCALLTYPE Unknown8() = 0;
  virtual HRESULT STDMETHODCALLTYPE Unknown9() = 0;
  virtual HRESULT STDMETHODCALLTYPE ConnectToMonitor(IUnknown * monitor) = 0;
};

// False when the launcher is not reachable; true when it showed or dismissed Start.
bool toggleStartOn(HMONITOR monitor) {
  using Microsoft::WRL::ComPtr;
  ComPtr<IServiceProvider> shell;
  if (FAILED(CoCreateInstance(kClsidImmersiveShell, nullptr,
                              CLSCTX_LOCAL_SERVER | CLSCTX_NO_CODE_DOWNLOAD,
                              IID_PPV_ARGS(&shell)))) {
    return false;
  }
  ComPtr<IImmersiveLauncher10RS> launcher;
  if (FAILED(shell->QueryService(kSidLauncher, IID_PPV_ARGS(&launcher))) || !launcher) {
    return false;
  }
  BOOL visible = FALSE;
  if (SUCCEEDED(launcher->IsVisible(&visible)) && visible) return SUCCEEDED(launcher->Dismiss());
  ComPtr<IImmersiveMonitorService> monitors;
  ComPtr<IUnknown> immersiveMonitor;
  if (SUCCEEDED(shell->QueryService(kSidMonitorService, IID_PPV_ARGS(&monitors))) && monitors &&
      SUCCEEDED(monitors->GetFromHandle(monitor, &immersiveMonitor)) && immersiveMonitor) {
    launcher->ConnectToMonitor(immersiveMonitor.Get());
  }
  // 11: the method Explorer's own Start button uses (ExplorerPatcher and Open-Shell pass it too).
  return SUCCEEDED(launcher->ShowStartView(11, 0));
}

}  // namespace

bool openStartMenuHere() {
  POINT cursor{};
  GetCursorPos(&cursor);
  const ComScope com(ComApartment::SingleThreaded);
  if (toggleStartOn(MonitorFromPoint(cursor, MONITOR_DEFAULTTOPRIMARY))) return true;
  qInfo() << "openStartMenuHere: the shell's launcher is not available; pressing the Windows key";
  return pressStartKey();
}

bool pressStartKey() {
  INPUT input[2] = {};
  input[0].type = INPUT_KEYBOARD;
  input[0].ki.wVk = VK_LWIN;
  input[1] = input[0];
  input[1].ki.dwFlags = KEYEVENTF_KEYUP;
  const UINT sent = SendInput(2, input, sizeof(INPUT));
  if (sent != 2)
    qWarning() << "pressStartKey: SendInput sent" << sent << "of 2, error" << GetLastError();
  return sent == 2;
}

}  // namespace waku::kernel
