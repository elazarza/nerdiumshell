#include "features/livewall/video_engine.h"

// windows.h first.
#include <windows.h>
#include <d3d10_1.h>
#include <d3d11.h>
#include <dxgi.h>
#include <mfapi.h>
#include <mfmediaengine.h>
#include <wrl/client.h>

#include <QDebug>
#include <atomic>
#include <mutex>

namespace waku::livewall {
namespace {

using Microsoft::WRL::ComPtr;

// Media Foundation once per process; COM once per render thread (never undone: the thread may
// host more engines later, and it ends with the process).
bool ensureMediaFoundation() {
  thread_local bool comJoined = false;
  if (!comJoined) {
    const HRESULT hr = CoInitializeEx(nullptr, COINIT_MULTITHREADED);
    comJoined = SUCCEEDED(hr) || hr == RPC_E_CHANGED_MODE;
  }
  static std::once_flag once;
  static bool started = false;
  std::call_once(once, [] { started = SUCCEEDED(MFStartup(MF_VERSION, MFSTARTUP_FULL)); });
  return started;
}

// The engine's events come on its own threads; only flags are set there.
class Notify final : public IMFMediaEngineNotify {
 public:
  HRESULT STDMETHODCALLTYPE QueryInterface(REFIID riid, void** out) override {
    if (!out) return E_POINTER;
    if (riid == __uuidof(IUnknown) || riid == __uuidof(IMFMediaEngineNotify)) {
      *out = static_cast<IMFMediaEngineNotify*>(this);
      AddRef();
      return S_OK;
    }
    *out = nullptr;
    return E_NOINTERFACE;
  }
  ULONG STDMETHODCALLTYPE AddRef() override { return ++refs_; }
  ULONG STDMETHODCALLTYPE Release() override {
    const ULONG left = --refs_;
    if (left == 0) delete this;
    return left;
  }
  HRESULT STDMETHODCALLTYPE EventNotify(DWORD event, DWORD_PTR param1, DWORD param2) override {
    if (event == MF_MEDIA_ENGINE_EVENT_ERROR) {
      if (!failed)
        qWarning().noquote() << QStringLiteral("livewall: video playback error %1 (hr 0x%2)")
                                    .arg(param1)
                                    .arg(static_cast<quint32>(param2), 8, 16, QLatin1Char('0'));
      failed = true;
    }
    if (event == MF_MEDIA_ENGINE_EVENT_CANPLAY || event == MF_MEDIA_ENGINE_EVENT_FIRSTFRAMEREADY)
      ready = true;
    if (event == MF_MEDIA_ENGINE_EVENT_ENDED) ended = true;
    return S_OK;
  }

  std::atomic<bool> failed{false};
  std::atomic<bool> ready{false};
  std::atomic<bool> ended{false};

 private:
  std::atomic<ULONG> refs_{1};
};

class Win32VideoEngine final : public VideoEngine {
 public:
  ~Win32VideoEngine() override {
    if (engine_) engine_->Shutdown();
    if (notify_) notify_->Release();
  }

  bool open(void* d3d11Device, const QString& path) override {
    const auto fail = [&path](const char* step, HRESULT hr) {
      qWarning().noquote() << QStringLiteral("livewall: cannot play %1: %2 (hr 0x%3)")
                                  .arg(path, QLatin1String(step))
                                  .arg(static_cast<quint32>(hr), 8, 16, QLatin1Char('0'));
      return false;
    };
    auto* renderDevice = static_cast<ID3D11Device*>(d3d11Device);
    if (!renderDevice) return fail("no Direct3D 11 device", E_POINTER);
    if (path.isEmpty() || !ensureMediaFoundation())
      return fail("Media Foundation did not start", E_FAIL);
    renderDevice_ = renderDevice;
    // The decoder needs a device made with video support, which the renderer's is not (as
    // WallRotate found): one of its own on the same graphics card, whose frames the renderer opens
    // as shared textures, so a frame never goes through the CPU.
    ComPtr<IDXGIDevice> dxgi;
    ComPtr<IDXGIAdapter> adapter;
    if (FAILED(renderDevice->QueryInterface(IID_PPV_ARGS(&dxgi))) ||
        FAILED(dxgi->GetAdapter(&adapter)))
      return fail("no graphics adapter", E_FAIL);
    const D3D_FEATURE_LEVEL levels[] = {D3D_FEATURE_LEVEL_11_1, D3D_FEATURE_LEVEL_11_0,
                                        D3D_FEATURE_LEVEL_10_1, D3D_FEATURE_LEVEL_10_0};
    if (const HRESULT hr = D3D11CreateDevice(
            adapter.Get(), D3D_DRIVER_TYPE_UNKNOWN, nullptr,
            D3D11_CREATE_DEVICE_VIDEO_SUPPORT | D3D11_CREATE_DEVICE_BGRA_SUPPORT, levels,
            ARRAYSIZE(levels), D3D11_SDK_VERSION, &decodeDevice_, nullptr, &decodeContext_);
        FAILED(hr)) {
      return fail("the decode device", hr);
    }
    // The decoder uses its device from its own threads.
    ComPtr<ID3D10Multithread> multithread;
    if (SUCCEEDED(decodeDevice_->QueryInterface(IID_PPV_ARGS(&multithread))))
      multithread->SetMultithreadProtected(TRUE);

    UINT token = 0;
    if (FAILED(MFCreateDXGIDeviceManager(&token, &manager_)) ||
        FAILED(manager_->ResetDevice(decodeDevice_.Get(), token))) {
      return fail("the device manager", E_FAIL);
    }
    ComPtr<IMFMediaEngineClassFactory> factory;
    if (const HRESULT hr = CoCreateInstance(CLSID_MFMediaEngineClassFactory, nullptr,
                                            CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&factory));
        FAILED(hr)) {
      return fail("the Media Engine", hr);
    }
    ComPtr<IMFAttributes> attributes;
    if (FAILED(MFCreateAttributes(&attributes, 3))) return fail("attributes", E_FAIL);
    notify_ = new Notify;
    attributes->SetUnknown(MF_MEDIA_ENGINE_DXGI_MANAGER, manager_.Get());
    attributes->SetUnknown(MF_MEDIA_ENGINE_CALLBACK, notify_);
    // RGBA: Qt Quick wraps an outside texture as RGBA (a BGRA one fails to get a shader view).
    attributes->SetUINT32(MF_MEDIA_ENGINE_VIDEO_OUTPUT_FORMAT, DXGI_FORMAT_R8G8B8A8_UNORM);
    if (const HRESULT hr = factory->CreateInstance(0, attributes.Get(), &engine_); FAILED(hr))
      return fail("creating the engine", hr);
    engine_->SetMuted(TRUE);
    engine_->SetLoop(TRUE);
    // Never autoplay: playback starts once it can play, and only while wanted (a covered screen
    // must not decode).
    engine_->SetAutoPlay(FALSE);
    BSTR source = SysAllocString(reinterpret_cast<const wchar_t*>(path.utf16()));
    const HRESULT hr = engine_->SetSource(source);
    SysFreeString(source);
    if (FAILED(hr)) return fail("opening the file", hr);
    return true;
  }

  void setPlaying(bool playing) override { wanted_ = playing; }

  QSize size() const override { return size_; }

  void* frame(bool* fresh) override {
    if (fresh) *fresh = false;
    if (!engine_ || failed()) return nullptr;
    // Start or stop with what is wanted, once the engine can play; loop by hand if the end comes.
    if (notify_->ready) {
      if (notify_->ended.exchange(false) && wanted_) {
        engine_->SetCurrentTime(0.0);
        playing_ = false;
      }
      if (wanted_ && !playing_) {
        playing_ = SUCCEEDED(engine_->Play());
      } else if (!wanted_ && playing_) {
        engine_->Pause();
        playing_ = false;
      }
    }
    LONGLONG pts = 0;
    if (engine_->OnVideoStreamTick(&pts) != S_OK) return shown_.Get();
    DWORD w = 0;
    DWORD h = 0;
    if (FAILED(engine_->GetNativeVideoSize(&w, &h)) || w == 0 || h == 0) return shown_.Get();
    if (!decoded_ || static_cast<int>(w) != size_.width() ||
        static_cast<int>(h) != size_.height()) {
      D3D11_TEXTURE2D_DESC desc{};
      desc.Width = w;
      desc.Height = h;
      desc.MipLevels = 1;
      desc.ArraySize = 1;
      desc.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
      desc.SampleDesc.Count = 1;
      desc.Usage = D3D11_USAGE_DEFAULT;
      desc.BindFlags = D3D11_BIND_RENDER_TARGET | D3D11_BIND_SHADER_RESOURCE;
      desc.MiscFlags = D3D11_RESOURCE_MISC_SHARED;
      decoded_.Reset();
      shown_.Reset();
      if (FAILED(decodeDevice_->CreateTexture2D(&desc, nullptr, &decoded_))) return nullptr;
      ComPtr<IDXGIResource> resource;
      HANDLE shared = nullptr;
      if (FAILED(decoded_.As(&resource)) || FAILED(resource->GetSharedHandle(&shared)) ||
          FAILED(renderDevice_->OpenSharedResource(shared, IID_PPV_ARGS(&shown_)))) {
        decoded_.Reset();
        return nullptr;
      }
      size_ = QSize(static_cast<int>(w), static_cast<int>(h));
    }
    const MFVideoNormalizedRect whole{0.0f, 0.0f, 1.0f, 1.0f};
    const RECT target{0, 0, static_cast<LONG>(w), static_cast<LONG>(h)};
    const MFARGB black{0, 0, 0, 255};
    if (SUCCEEDED(engine_->TransferVideoFrame(decoded_.Get(), &whole, &target, &black))) {
      decodeContext_->Flush();  // the renderer reads it next
      if (fresh) *fresh = true;
    }
    return shown_.Get();
  }

  bool failed() const override { return notify_ && notify_->failed; }

 private:
  ID3D11Device* renderDevice_ = nullptr;
  ComPtr<ID3D11Device> decodeDevice_;
  ComPtr<ID3D11DeviceContext> decodeContext_;
  ComPtr<IMFDXGIDeviceManager> manager_;
  ComPtr<IMFMediaEngine> engine_;
  ComPtr<ID3D11Texture2D> decoded_;  // on the decode device
  ComPtr<ID3D11Texture2D> shown_;    // the same texture, opened on the render device
  Notify* notify_ = nullptr;
  QSize size_;
  bool wanted_ = true;
  bool playing_ = false;
};

}  // namespace

std::unique_ptr<VideoEngine> makeWin32VideoEngine() { return std::make_unique<Win32VideoEngine>(); }

}  // namespace waku::livewall
