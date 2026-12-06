#include <windows.h>
#include <endpointvolume.h>
#include <mmdeviceapi.h>
#include <winrt/base.h>

#include <chrono>

#include "features/audio/audio_meter.h"

namespace waku::audio {
namespace {

// Reads IAudioMeterInformation of the default endpoint. The device is looked up again every few
// seconds and after any failure, so a change of the default device is followed without a COM
// notification client.
class WasapiPeakReader final : public PeakReader {
 public:
  explicit WasapiPeakReader(AudioFlow flow) : flow_(flow) {}

  std::vector<float> channelPeaks() override {
    const auto now = std::chrono::steady_clock::now();
    if (!meter_ || now - acquired_ > std::chrono::seconds(3)) acquire(now);
    if (!meter_) return {};
    UINT count = 0;
    if (FAILED(meter_->GetMeteringChannelCount(&count)) || count == 0 || count > 32) {
      meter_ = nullptr;
      return {};
    }
    std::vector<float> peaks(count, 0.0f);
    if (FAILED(meter_->GetChannelsPeakValues(count, peaks.data()))) {
      meter_ = nullptr;
      return {};
    }
    return peaks;
  }

 private:
  void acquire(std::chrono::steady_clock::time_point now) {
    acquired_ = now;
    meter_ = nullptr;
    if (!enumerator_) {
      if (FAILED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL,
                                  __uuidof(IMMDeviceEnumerator), enumerator_.put_void()))) {
        enumerator_ = nullptr;
        return;
      }
    }
    winrt::com_ptr<IMMDevice> device;
    const EDataFlow dataFlow = flow_ == AudioFlow::Render ? eRender : eCapture;
    if (FAILED(enumerator_->GetDefaultAudioEndpoint(dataFlow, eConsole, device.put()))) return;
    winrt::com_ptr<IAudioMeterInformation> meter;
    if (FAILED(device->Activate(__uuidof(IAudioMeterInformation), CLSCTX_ALL, nullptr,
                                meter.put_void())))
      return;
    meter_ = meter;
  }

  AudioFlow flow_;
  winrt::com_ptr<IMMDeviceEnumerator> enumerator_;
  winrt::com_ptr<IAudioMeterInformation> meter_;
  std::chrono::steady_clock::time_point acquired_{};
};

}  // namespace

std::unique_ptr<PeakReader> createSystemPeakReader(AudioFlow flow) {
  return std::make_unique<WasapiPeakReader>(flow);
}

}  // namespace waku::audio
