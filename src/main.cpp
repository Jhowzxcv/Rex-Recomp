// Rex-Recomp — autor: Jhowzxcv (https://github.com/Jhowzxcv)
// genrex - ReXGlue Recompiled Project

#include <rex/app/title_app.h>

#include "generated/default/genrex_init.h"
#include "genrex_crash_dump.h"
#include "genrex_input_script.h"

class GenrexApp : public rex::app::TitleApp {
 public:
  GenrexApp() : TitleApp("genrex", kPPCImageConfig) {}

 protected:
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
};

REX_TITLE_APP(GenrexApp)
