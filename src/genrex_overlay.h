// Rex-Recomp — autor: Jhowzxcv (https://github.com/Jhowzxcv)
// Configurações próprias do port (escopo "genrex" no genrex.toml) e o overlay
// de FPS (F5). O FPS conta as apresentações do jogo (chamada a VdSwap), não os
// quadros da janela.
#pragma once

namespace rex {
class SettingOwner;
}
namespace rex::ui {
class IUISystem;
}

namespace genrex {

// genrex.show_fps — registrar em OnConfigure.
rex::SettingOwner& Settings();

// Registra o overlay "fps" (tecla F5, setting ui.bind.fps) e o mostra quando
// genrex.show_fps está ligado. Exige a janela aberta (OnTitleLaunch).
void AddOverlays(rex::ui::IUISystem& ui);

}  // namespace genrex
