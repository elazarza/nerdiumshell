#pragma once

#include <optional>
#include <vector>

#include "features/desktop_state/desktop_probe.h"

namespace waku::desktop_state {

// Test double of DesktopProbe: public values the test edits, call counters, no Win32.
class FakeProbe final : public DesktopProbe {
 public:
  LockKeys lockKeys() override {
    ++reads;
    return keys;
  }
  KeyboardLayoutInfo keyboardLayout() override { return layout; }
  std::vector<KeyboardLayoutInfo> keyboardLayouts() override { return layouts; }
  bool activateKeyboardLayout(const QString& id) override {
    for (const KeyboardLayoutInfo& info : layouts) {
      if (info.id != id) continue;
      layout = info;
      ++switches;
      return true;
    }
    return false;
  }
  std::optional<double> idleSeconds() override { return idle; }
  void setKeepAwake(bool value) override {
    awake = value;
    ++awakeCalls;
  }

  LockKeys keys;
  KeyboardLayoutInfo layout{QStringLiteral("EN"), QStringLiteral("English (United States)"),
                            QStringLiteral("04090409")};
  std::optional<double> idle = 0.0;
  bool awake = false;
  int awakeCalls = 0;
  int reads = 0;
  std::vector<KeyboardLayoutInfo> layouts;
  int switches = 0;
};

}  // namespace waku::desktop_state
