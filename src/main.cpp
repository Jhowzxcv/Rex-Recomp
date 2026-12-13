// Generator Rex Recompiled — autor: Jhowzxcv (https://github.com/Jhowzxcv)
// genrex - ReXGlue Recompiled Project

#include <rex/app/title_app.h>

#include "generated/default/genrex_init.h"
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
};

REX_TITLE_APP(GenrexApp)
