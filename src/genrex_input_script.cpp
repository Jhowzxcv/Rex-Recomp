// Generator Rex Recompiled — autor: Jhowzxcv (https://github.com/Jhowzxcv)
// genrex - driver de entrada "script" (ver genrex_input_script.h e docs/TESTING.md).
#include "genrex_input_script.h"

#include <algorithm>
#include <array>
#include <atomic>
#include <chrono>
#include <cstdlib>
#include <format>
#include <fstream>
#include <memory>
#include <mutex>
#include <span>
#include <sstream>
#include <string>
#include <string_view>
#include <vector>

#include <rex/driver.h>
#include <rex/driver_context.h>
#include <rex/driver_module.h>
#include <rex/driver_registration.h>
#include <rex/hid/input_driver.h>
#include <rex/hid/pad.h>
#include <rex/logging/log_category.h>

#include "genrex_input_script_parse.h"

namespace genrex {
namespace {

using Clock = std::chrono::steady_clock;
constexpr rex::hid::PadDeviceID kScriptPad{0x47524558ull};  // "GREX"

class ScriptInputDriver final : public rex::hid::IInputDriver {
 public:
  std::string_view GetName() const override { return "script"; }

  rex::Result<void> Initialize(rex::IDriverContext&) override {
    const char* path = std::getenv("GENREX_INPUT_SCRIPT");
    if (!path || !*path) {
      return rex::Err(rex::ErrorCategory::kConfig,
                      "driver 'script' sem roteiro: defina GENREX_INPUT_SCRIPT=<arquivo>");
    }
    std::ifstream in(path);
    if (!in) {
      return rex::Err(rex::ErrorCategory::kIO, std::format("roteiro não abre: {}", path));
    }
    std::stringstream text;
    text << in.rdbuf();
    auto parsed = script::Parse(text.str());
    if (!parsed.error.empty()) {
      return rex::Err(rex::ErrorCategory::kConfig, std::format("roteiro {}: {}", path, parsed.error));
    }
    events_ = std::move(parsed.events);
    logged_.assign(events_.size(), false);
    start_ = Clock::now();
    REXHID_INFO("script: {} eventos de {}", events_.size(), path);
    return rex::Ok();
  }

  void Shutdown() override {}

  rex::u64 GetDeviceRevision() const override { return 1; }

  void EnumerateDevices(std::vector<rex::hid::PadDevice>& out) override {
    out.clear();
    rex::hid::PadDevice device;
    device.id = kScriptPad;
    device.name = "GenRex Script Pad";
    device.info.type = rex::hid::PadType::kX360;
    device.identity.serial = "genrex-script";
    out.push_back(std::move(device));
  }

  rex::Result<rex::hid::PadState> GetDeviceState(rex::hid::PadDeviceID id) override {
    if (!(id == kScriptPad)) {
      return std::unexpected(rex::Error(rex::ErrorCategory::kNotFound, "pad desconhecido"));
    }
    const double t = std::chrono::duration<double>(Clock::now() - start_).count();
    std::lock_guard lock(mutex_);
    for (size_t i = 0; i < events_.size(); ++i) {
      if (!logged_[i] && t >= events_[i].start) {
        logged_[i] = true;
        REXHID_INFO("script: t={:.2f}s linha {}: {}", t, events_[i].line, events_[i].text);
      }
    }
    return script::StateAt(events_, t);
  }

  rex::Result<rex::hid::PadCapabilities> GetDeviceCapabilities(rex::hid::PadDeviceID id) override {
    if (!(id == kScriptPad)) {
      return std::unexpected(rex::Error(rex::ErrorCategory::kNotFound, "pad desconhecido"));
    }
    rex::hid::PadCapabilities caps;
    caps.supported.buttons = 0xF7FF;  // todos os botões, guide incluído
    caps.supported.left_trigger = 0xFF;
    caps.supported.right_trigger = 0xFF;
    caps.supported.thumb_lx = caps.supported.thumb_ly = static_cast<rex::i16>(0xFFC0);
    caps.supported.thumb_rx = caps.supported.thumb_ry = static_cast<rex::i16>(0xFFC0);
    caps.motors = {0xFFFF, 0xFFFF};
    return caps;
  }

  rex::Result<void> SetDeviceVibration(rex::hid::PadDeviceID id,
                                       const rex::hid::PadVibration&) override {
    if (!(id == kScriptPad)) {
      return rex::Err(rex::ErrorCategory::kNotFound, "pad desconhecido");
    }
    return rex::Ok();
  }

 private:
  std::mutex mutex_;
  std::vector<script::Event> events_;
  std::vector<bool> logged_;
  Clock::time_point start_{};
};

std::unique_ptr<rex::IDriver> CreateScriptDriver() {
  return std::make_unique<ScriptInputDriver>();
}

constexpr std::array<rex::DriverRegistration, 1> kDrivers = {
    rex::DriverRegistration{rex::DriverType::kInput, "script", rex::GraphicsFamily::kNone,
                            &CreateScriptDriver}};

class ScriptInputModuleImpl final : public rex::IModule, public rex::IDriverModule {
 public:
  REX_MODULE_SERVES(rex::IDriverModule)

  std::string_view GetName() const override { return "genrex-input-script"; }
  rex::Result<void> Connect(rex::IInterfaceFactory&) override { return rex::Ok(); }
  void Disconnect() override {}
  rex::Result<void> Init() override { return rex::Ok(); }
  void Shutdown() override {}
  rex::IInterface* QueryInterface(std::string_view name, rex::u32 version) override {
    return rex::FindModuleInterface<rex::IDriverModule>(*this, name, version);
  }
  std::span<const rex::DriverRegistration> GetDrivers() const override { return kDrivers; }
};

}  // namespace

rex::IModule& ScriptInputModule() {
  static ScriptInputModuleImpl instance;
  return instance;
}

}  // namespace genrex
