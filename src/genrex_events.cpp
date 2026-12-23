// Rex-Recomp — autor: Jhowzxcv (https://github.com/Jhowzxcv)
// genrex - carga de missões (D-025, docs/TESTING.md § Abrir uma missão direto).
//
// A campanha é um roteiro do jogo que carrega cada fase ao receber um evento. Cada carga vai para
// o log, para um crash dizer em que missão foi. "Continue" num save do começo manda
// "load_action_1" (a queda livre); com GENREX_MISSION definida, o evento entregue é o da missão
// pedida. Sem a variável, o jogo não muda.
#include "genrex_events.h"

#include "generated/default/genrex_funcs.h"

#include <algorithm>
#include <array>
#include <atomic>
#include <cstdlib>
#include <string>
#include <string_view>
#include <utility>

#include <rex/logging/log_category.h>
#include <rex/ppc/call.h>
#include <rex/ppc/midasm.h>

namespace {

// Identificadores dos eventos "campaign_layer~userevent_load_<nome>".
constexpr std::array<std::pair<std::string_view, rex::u64>, 15> kLoadEvents = {{
    {"action_1", 0x5CA888A57E29A142ull},
    {"action_2", 0x5CA888A5736A879Bull},
    {"action_3", 0x5CA888A577AB9A2Cull},
    {"hub_1", 0x0A84BB5B1FB4B541ull},
    {"hub_2", 0x0A84BB5B12F79398ull},
    {"hub_3", 0x0A84BB5B16368E2Full},
    {"hub_4", 0x0A84BB5B0871DE2Aull},
    {"hub_5", 0x0A84BB5B0CB0C39Dull},
    {"level_1", 0xF39481839DE65510ull},
    {"level_2", 0xF394818390A573C9ull},
    {"level_3", 0xF394818394646E7Eull},
    {"level_4", 0xF39481838A233E7Bull},
    {"level_5", 0xF39481838EE223CCull},
    {"level_7", 0xF3948183876018A2ull},
    {"level_8", 0xF3948183BF2FA51Full},
}};
constexpr rex::u64 kFirstLoadEvent = kLoadEvents[0].second;

std::atomic<bool> g_mission_load_requested{false};

rex::u64 RequestedLoadEvent() {
  char* value = nullptr;
  size_t length = 0;
  if (_dupenv_s(&value, &length, "GENREX_MISSION") != 0 || !value) {
    return 0;
  }
  const std::string name(value);
  std::free(value);
  for (const auto& [event_name, key] : kLoadEvents) {
    if (event_name == name) {
      REXSYS_INFO("Rex-Recomp: teste de missão, a campanha vai abrir {}", name);
      return key;
    }
  }
  REXSYS_WARN("Rex-Recomp: GENREX_MISSION={} não existe", name);
  return 0;
}

}  // namespace

bool genrex::MissionLoadRequested() { return g_mission_load_requested.load(); }

// Envio de um evento a uma entidade (sub_82FEB0F0): r11 é o identificador.
REX_MIDASM_HOOK(GenrexMissionLoad, (PPCRegister& key)) {
  static const rex::u64 requested = RequestedLoadEvent();
  if (requested && key.u64 == kFirstLoadEvent) {
    key.u64 = requested;
  }
  const auto event = std::ranges::find(kLoadEvents, key.u64, &std::pair<std::string_view, rex::u64>::second);
  if (event != kLoadEvents.end()) {
    REXSYS_INFO("Rex-Recomp: carregando a missão {}", event->first);
    g_mission_load_requested = true;
  }
}
REX_MIDASM_AT(GenrexMissionLoad, 0x82FEB110, before, r11);
