// Rex-Recomp — autor: Jhowzxcv (https://github.com/Jhowzxcv)
// genrex - ReXGlue Recompiled Project

#include <rex/app/title_app.h>
#include <rex/logging/log_category.h>
#include <rex/settings_registry.h>

#include "generated/default/genrex_init.h"
#include "genrex_crash_dump.h"
#include "genrex_input_script.h"
#include "genrex_overlay.h"

class GenrexApp : public rex::app::TitleApp {
 public:
  GenrexApp() : TitleApp("genrex", kPPCImageConfig) {}

 protected:
  // Configurações próprias do port (genrex.*), lidas do genrex.toml como as do runtime.
  rex::Result<void> OnConfigure(rex::SettingsRegistry& settings) override {
    if (auto base = TitleApp::OnConfigure(settings); !base) {
      return base;
    }
    return settings.Register(genrex::Settings());
  }

  // Módulos de código do projeto: o driver de entrada "script" (testes reprodutíveis).
  // Só entra em uso quando --hid.drivers o lista.
  void OnRegisterModules(std::vector<rex::IModule*>& modules) override {
    TitleApp::OnRegisterModules(modules);
    modules.push_back(&genrex::ScriptInputModule());
  }

  // O runtime instala o relatório de crash na inicialização; o dump entra
  // depois, por cima dele, para gravar o estado antes do relatório (D-017).
  void OnRun() override {
    genrex::InstallCrashDump();
    TitleApp::OnRun();
  }

  // A janela já existe aqui: overlay de FPS (F5).
  rex::Result<void> OnTitleLaunch(rex::kernel::TitleRuntime& title) override {
    genrex::AddOverlays(GetUI());
    return TitleApp::OnTitleLaunch(title);
  }
};

REX_TITLE_APP(GenrexApp)
