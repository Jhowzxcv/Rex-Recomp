// Rex-Recomp — autor: Jhowzxcv (https://github.com/Jhowzxcv)
// Overlay de FPS e configurações próprias — ver genrex_overlay.h.
#include "genrex_overlay.h"

#include <array>
#include <atomic>
#include <chrono>
#include <memory>

#include <imgui.h>

#include <rex/input_keys.h>
#include <rex/logging/log_category.h>
#include <rex/ppc/midasm.h>
#include <rex/setting.h>
#include <rex/ui/ui_system.h>

namespace {

// Apresentações do jogo desde o início (hook em VdSwap, abaixo).
std::atomic<rex::u64> g_presents{0};

class GenrexSettings final : public rex::SettingOwner {
 public:
  GenrexSettings() : SettingOwner("genrex") {}

  REX_SETTING(bool, show_fps, false, "Mostra o FPS do jogo no canto da tela (F5 alterna)");
};

GenrexSettings& TheSettings() {
  static GenrexSettings settings;
  return settings;
}

class FpsOverlay final : public rex::ui::DialogBase {
 public:
  bool Draw(ImGuiIO&) override {
    using Clock = std::chrono::steady_clock;
    const Clock::time_point now = Clock::now();
    const double elapsed = std::chrono::duration<double>(now - last_time_).count();
    if (elapsed >= 0.5) {
      const rex::u64 presents = g_presents.load(std::memory_order_relaxed);
      fps_ = static_cast<double>(presents - last_presents_) / elapsed;
      last_presents_ = presents;
      last_time_ = now;
    }
    const ImGuiViewport* viewport = ImGui::GetMainViewport();
    ImGui::SetNextWindowPos(ImVec2(viewport->WorkPos.x + 10.0f, viewport->WorkPos.y + 10.0f),
                            ImGuiCond_Always);
    ImGui::SetNextWindowBgAlpha(0.5f);
    constexpr ImGuiWindowFlags kFlags =
        ImGuiWindowFlags_NoDecoration | ImGuiWindowFlags_AlwaysAutoResize |
        ImGuiWindowFlags_NoSavedSettings | ImGuiWindowFlags_NoFocusOnAppearing |
        ImGuiWindowFlags_NoNav | ImGuiWindowFlags_NoInputs | ImGuiWindowFlags_NoMove;
    if (ImGui::Begin("##genrex_fps", nullptr, kFlags)) {
      ImGui::Text("%.0f FPS", fps_);
      if (fps_ > 0.5) {
        ImGui::TextDisabled("%.1f ms", 1000.0 / fps_);
      }
    }
    ImGui::End();
    return true;
  }

 private:
  std::chrono::steady_clock::time_point last_time_ = std::chrono::steady_clock::now();
  rex::u64 last_presents_ = g_presents.load(std::memory_order_relaxed);
  double fps_ = 0.0;
};

std::unique_ptr<rex::ui::IDialog> CreateFpsOverlay(rex::ui::IUISystem&) {
  return std::make_unique<FpsOverlay>();
}

}  // namespace

// Cada quadro do jogo termina em VdSwap; a única chamada fica em sub_824C4788.
REX_MIDASM_HOOK(GenrexCountPresent, (rex::u32 /*unused*/)) {
  g_presents.fetch_add(1, std::memory_order_relaxed);
}
REX_MIDASM_AT(GenrexCountPresent, 0x824C4B10, before, r3);

namespace genrex {

rex::SettingOwner& Settings() {
  return TheSettings();
}

void AddOverlays(rex::ui::IUISystem& ui) {
  static constexpr std::array<rex::ui::OverlayConfig, 1> kOverlays = {{
      {"fps", {rex::VirtualKey::kF5}, &CreateFpsOverlay},
  }};
  if (auto added = ui.AddOverlays(kOverlays); !added) {
    REXSYS_WARN("Rex-Recomp: overlay de FPS indisponível: {}", added.error().message);
    return;
  }
  if (TheSettings().show_fps.Get()) {
    ui.ShowOverlay("fps", true);
  }
}

}  // namespace genrex
