// genrex - ReXGlue Recompiled Project

#include <rex/app/title_app.h>

#include "generated/default/genrex_init.h"

class GenrexApp : public rex::app::TitleApp {
 public:
  GenrexApp() : TitleApp("genrex", kPPCImageConfig) {}
};

REX_TITLE_APP(GenrexApp)
