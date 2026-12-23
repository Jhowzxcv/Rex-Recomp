// Rex-Recomp — autor: Jhowzxcv (https://github.com/Jhowzxcv)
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
#include <thread>
#include <vector>

#include <rex/driver.h>
#include <rex/driver_context.h>
#include <rex/driver_module.h>
#include <rex/driver_registration.h>
#include <rex/hid/input_driver.h>
#include <rex/hid/pad.h>
#include <rex/chrono.h>
#include <rex/logging/log_category.h>
#include <rex/settings_registry.h>

#include "genrex_crash_dump.h"
#include "genrex_events.h"
#include "genrex_input_script_parse.h"
#include "genrex_memtool.h"

namespace genrex {
namespace {

using Clock = std::chrono::steady_clock;

// Valor de uma variável de ambiente, vazio quando não existe.
std::string EnvVar(const char* name) {
#ifdef _WIN32
  char* value = nullptr;
  size_t length = 0;
  if (_dupenv_s(&value, &length, name) != 0 || value == nullptr) return {};
  std::string result(value);
  std::free(value);
  return result;
#else
  const char* value = std::getenv(name);
  return value ? value : "";
#endif
}
constexpr rex::hid::PadDeviceID kScriptPad{0x47524558ull};  // "GREX"
// Abertura do roteiro sem a missão carregar por este tempo (s) = menu travado.
constexpr double kOpeningLimit = 120.0;

class ScriptInputDriver final : public rex::hid::IInputDriver {
 public:
  std::string_view GetName() const override { return "script"; }

  rex::Result<void> Initialize(rex::IDriverContext&) override {
    const std::string path = EnvVar("GENREX_INPUT_SCRIPT");
    const std::string live = EnvVar("GENREX_INPUT_LIVE");
    if (path.empty() && live.empty()) {
      return rex::Err(rex::ErrorCategory::kConfig,
                      "driver 'script' sem roteiro: defina GENREX_INPUT_SCRIPT e/ou GENREX_INPUT_LIVE");
    }
    if (!path.empty()) {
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
      if (parsed.opening) {
        opening_.assign(events_.begin(), events_.begin() + static_cast<std::ptrdiff_t>(parsed.opening));
        events_.erase(events_.begin(), events_.begin() + static_cast<std::ptrdiff_t>(parsed.opening));
      }
      REXHID_INFO("script: {} eventos de {}", events_.size(), path);
    }
    if (!live.empty()) {
      // Modo ao vivo: linhas acrescentadas a este arquivo durante a execução viram
      // eventos com início relativo ao momento em que são lidas.
      live_path_ = live;
      std::ifstream in(live_path_, std::ios::binary | std::ios::ate);
      live_offset_ = in ? static_cast<std::streamoff>(in.tellg()) : 0;
      REXHID_INFO("script: modo ao vivo em {} (a partir do byte {})", live_path_, live_offset_);
    }
    logged_.assign(events_.size(), false);
    start_ = Clock::now();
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
    memtool::ApplyFreezes();
    std::lock_guard lock(mutex_);
    if (!opening_.empty() && MissionLoadRequested()) {
      // Daqui em diante os tempos contam da carga da missão.
      opening_.clear();
      start_ = Clock::now();
      last_rate_log_ = 0.0;
      last_live_poll_ = -1.0;
      REXHID_INFO("script: missão carregando, começa a segunda parte do roteiro");
    }
    const double t = std::chrono::duration<double>(Clock::now() - start_).count();
    // Ritmo do jogo: ele lê o controle uma vez por quadro, então leituras/s ≈ quadros/s.
    ++reads_;
    if (t - last_rate_log_ >= 10.0) {
      REXHID_INFO("script: {:.1f} leituras de controle/s (≈ quadros/s)", reads_ / (t - last_rate_log_));
      reads_ = 0;
      last_rate_log_ = t;
    }
    if (!live_path_.empty() && t - last_live_poll_ >= 0.05) {
      last_live_poll_ = t;
      PollLive(t);
    }
    if (!opening_.empty()) {
      if (t >= kOpeningLimit && !opening_stuck_) {
        // P-006: "Continue" às vezes não responde. O dump mostra o que cada thread espera.
        opening_stuck_ = true;
        REXHID_WARN("script: a missão não carregou em {:.0f} s; gravando um dump das threads", t);
        genrex::RequestCrashTest();
      }
      return script::StateAt(opening_, script::OpeningTime(opening_, t));
    }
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
  // Lê as linhas completas novas do arquivo ao vivo e agenda cada evento a partir de t.
  void PollLive(double t) {
    std::ifstream in(live_path_, std::ios::binary);
    if (!in) return;
    in.seekg(0, std::ios::end);
    const std::streamoff size = in.tellg();
    if (size < live_offset_) live_offset_ = 0;  // arquivo recriado
    if (size == live_offset_) return;
    in.seekg(live_offset_);
    std::string chunk(static_cast<size_t>(size - live_offset_), '\0');
    in.read(chunk.data(), static_cast<std::streamsize>(chunk.size()));
    const size_t end = chunk.rfind('\n');
    if (end == std::string::npos) return;  // linha ainda incompleta
    chunk.resize(end + 1);
    live_offset_ += static_cast<std::streamoff>(chunk.size());
    // Comandos de controle (não são eventos do controle):
    //   speed <fator>        relógio do jogo e vblank a <fator> (0.1 = câmera lenta 10x)
    //   set <nome> <valor>   muda uma configuração do runtime (REX_SETTINGS().SetText)
    //   mem <comando>        ferramenta de memória (genrex_memtool.h)
    //   crash                crash de teste numa thread do jogo (testa o dump, D-017)
    std::string pad_lines;
    std::istringstream lines(chunk);
    for (std::string line; std::getline(lines, line);) {
      std::istringstream words(line);
      std::string verb;
      words >> verb;
      if (verb == "speed") {
        double factor = 0.0;
        if (!(words >> factor) || factor < 0.05 || factor > 4.0) {
          REXHID_WARN("script ao vivo: speed exige fator entre 0.05 e 4: {}", line);
          continue;
        }
        // Fora do lock do InputSystem (estamos dentro de GetDeviceState): mudar
        // configurações dispara callbacks que podem voltar ao sistema de entrada.
        std::thread([factor] {
          rex::Clock::SetGuestTimeScalar(factor);
          auto r = REX_SETTINGS().SetText("gpu.vblank_rate", std::format("{}", 60.0 * factor));
          REXHID_INFO("script: speed {} (vblank {} Hz){}", factor, 60.0 * factor,
                      r ? "" : " — vblank recusado: " + r.error().message);
        }).detach();
        continue;
      }
      if (verb == "mem") {
        std::string rest;
        std::getline(words, rest);
        const size_t first = rest.find_first_not_of(' ');
        memtool::Command(first == std::string::npos ? std::string() : rest.substr(first));
        continue;
      }
      if (verb == "crash") {
        REXHID_WARN("script: crash de teste pedido");
        genrex::RequestCrashTest();
        continue;
      }
      if (verb == "set") {
        std::string name, value;
        words >> name;
        std::getline(words, value);
        value.erase(0, value.find_first_not_of(' '));
        std::thread([name, value] {  // fora do lock do InputSystem (ver speed)
          auto r = REX_SETTINGS().SetText(name, value);
          if (r) {
            REXHID_INFO("script: set {} = {}", name, value);
          } else {
            REXHID_WARN("script: set {} = {} recusado: {}", name, value, r.error().message);
          }
        }).detach();
        continue;
      }
      pad_lines += line;
      pad_lines += '\n';
    }
    auto parsed = script::Parse(pad_lines);
    if (!parsed.error.empty()) {
      REXHID_WARN("script ao vivo: {} (bloco ignorado)", parsed.error);
      return;
    }
    for (auto& ev : parsed.events) {
      ev.start += t;
      events_.push_back(std::move(ev));
      logged_.push_back(false);
    }
  }

  std::mutex mutex_;
  std::string live_path_;
  std::streamoff live_offset_ = 0;
  double last_live_poll_ = -1.0;
  double last_rate_log_ = 0.0;
  rex::u64 reads_ = 0;
  std::vector<script::Event> events_;
  std::vector<script::Event> opening_;
  bool opening_stuck_ = false;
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
