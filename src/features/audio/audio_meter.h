#pragma once

#include <memory>
#include <vector>

#include "features/audio/audio_endpoints.h"

namespace waku::audio {

// The peak level of the default output or input endpoint, per channel, from 0 to 1. The value is
// the endpoint's own meter (after the app mix, before the endpoint volume), as the Windows volume
// mixer shows it. An input endpoint only meters while some program captures from it.
class PeakReader {
 public:
  virtual ~PeakReader() = default;
  // The channel peaks now; empty when there is no endpoint or it cannot be read.
  virtual std::vector<float> channelPeaks() = 0;
};

// The Windows reader (WASAPI IAudioMeterInformation) for the default endpoint of `flow`. It
// follows changes of the default device.
std::unique_ptr<PeakReader> createSystemPeakReader(AudioFlow flow);

}  // namespace waku::audio
