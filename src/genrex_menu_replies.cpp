// Rex-Recomp — autor: Jhowzxcv (https://github.com/Jhowzxcv)
// D-036: respostas dos menus em Flash entregues pela thread do jogo (P-009 e P-006).
//
// O menu em Flash roda na thread de desenho 2D e responde ao jogo por um ouvinte, que guarda o
// nome ("select") numa lista e depois o argumento ("0") em outra. A thread do jogo olha o
// primeiro de cada lista a cada quadro. Nada protege as listas, e daí saem três defeitos:
//   - nos menus derivados de BehaviourBaseMenu e no "Press START", o jogo retira o primeiro item
//     no fim da leitura mesmo sem ter lido nada. Uma resposta que chega nesse meio some: o menu
//     já se fechou, o jogo segue esperando e a pausa nunca termina;
//   - se chega só o nome, o jogo lê a resposta sem o argumento;
//   - a lista pode ser realocada por uma thread enquanto a outra a percorre.
//
// Aqui a resposta espera inteira numa fila com trava, e a thread do jogo a entrega pela função
// original logo antes de ler. As listas passam a ser de uma thread só.
#include "genrex_menu_replies.h"

#include "generated/default/genrex_funcs.h"

#include <optional>
#include <string>

#include <rex/kernel/guest_memory.h>
#include <rex/kernel/memory_view.h>
#include <rex/kernel/title_runtime.h>
#include <rex/logging/log_category.h>
#include <rex/ppc/hook.h>
#include <rex/ppc/midasm.h>
#include <rex/ppc/stack.h>

// OnCallback de cada ouvinte que guarda nome e argumento em listas.
REX_IMPORT(__imp__sub_830AF5A0, StoreMenuReply,
           void(rex::u32 callback, rex::u32 movie, rex::u32 name, rex::u32 argument));
REX_IMPORT(__imp__sub_830AA828, StoreMainMenuReply,
           void(rex::u32 callback, rex::u32 movie, rex::u32 name, rex::u32 argument));
REX_IMPORT(__imp__sub_8303A798, StoreStartMenuReply,
           void(rex::u32 callback, rex::u32 movie, rex::u32 name, rex::u32 argument));
REX_IMPORT(__imp__sub_830AE530, StoreBuildSelectionReply,
           void(rex::u32 callback, rex::u32 movie, rex::u32 name, rex::u32 argument));

namespace {

// Folga para o maior texto visto (a lista de textos do menu, ~300 bytes) sem ameaçar a pilha.
constexpr std::size_t kMaxReplyText = 4096;

// Posição do ouvinte dentro do objeto que o lê.
constexpr rex::u32 kMenuCallback = 0x1C;
constexpr rex::u32 kMainMenuCallback = 0x58;
constexpr rex::u32 kStartMenuCallback = 0x2C;
constexpr rex::u32 kBuildSelectionCallback = 0x80;

genrex::MenuReplyQueue& Replies() {
  static genrex::MenuReplyQueue queue;
  return queue;
}

thread_local bool t_delivering = false;

std::optional<std::string> ReadGuestText(rex::u32 address) {
  auto* memory = REX_GUEST_MEMORY();
  if (!address || !memory) {
    return std::nullopt;
  }
  std::string text;
  while (text.size() < kMaxReplyText) {
    const auto value = memory->Load<rex::u8>(address + static_cast<rex::u32>(text.size()));
    if (!value) {
      return std::nullopt;
    }
    if (*value == 0) {
      return text;
    }
    text.push_back(static_cast<char>(*value));
  }
  return std::nullopt;
}

// Verdadeiro = a resposta ficou na fila e a função original não roda agora. Um texto que não dá
// para copiar segue o caminho original.
bool QueueReply(rex::u32 callback, rex::u32 name, rex::u32 argument) {
  if (t_delivering) {
    return false;
  }
  auto name_text = ReadGuestText(name);
  auto argument_text = ReadGuestText(argument);
  if (!name_text || !argument_text) {
    REXSYS_WARN("Rex-Recomp: resposta de menu fora da fila (ouvinte {:08X})", callback);
    return false;
  }
  Replies().Post(callback, {std::move(*name_text), std::move(*argument_text)});
  return true;
}

template <typename Store>
void DeliverReplies(rex::u32 callback, Store& store) {
  const auto replies = Replies().Take(callback);
  if (replies.empty()) {
    return;
  }
  t_delivering = true;
  for (const auto& reply : replies) {
    rex::ppc::StackFrame frame;
    const auto name = frame.PushString(reply.name);
    const auto argument = frame.PushString(reply.argument);
    // Nenhuma das funções originais usa o filme (segundo argumento).
    store(callback, 0, name.GetGuestAddress(), argument.GetGuestAddress());
  }
  t_delivering = false;
}

void DeliverMenuReplies(rex::u32 menu, PPCContext& ctx) {
  if (!genrex::CalledByMenuReader(static_cast<rex::u32>(ctx.lr))) {
    DeliverReplies(menu + kMenuCallback, StoreMenuReply);
  }
}

}  // namespace

// Chegada das respostas (thread de desenho 2D).
REX_MIDASM_RETURN_IF(GenrexQueueMenuReply, (rex::u32 callback, rex::u32 name, rex::u32 argument)) {
  return QueueReply(callback, name, argument);
}
REX_MIDASM_AT(GenrexQueueMenuReply, 0x830AF5A0, before, r3, r5, r6);
REX_MIDASM_RETURN_IF(GenrexQueueMainMenuReply,
                     (rex::u32 callback, rex::u32 name, rex::u32 argument)) {
  return QueueReply(callback, name, argument);
}
REX_MIDASM_AT(GenrexQueueMainMenuReply, 0x830AA828, before, r3, r5, r6);
REX_MIDASM_RETURN_IF(GenrexQueueStartMenuReply,
                     (rex::u32 callback, rex::u32 name, rex::u32 argument)) {
  return QueueReply(callback, name, argument);
}
REX_MIDASM_AT(GenrexQueueStartMenuReply, 0x8303A798, before, r3, r5, r6);
REX_MIDASM_RETURN_IF(GenrexQueueBuildSelectionReply,
                     (rex::u32 callback, rex::u32 name, rex::u32 argument)) {
  return QueueReply(callback, name, argument);
}
REX_MIDASM_AT(GenrexQueueBuildSelectionReply, 0x830AE530, before, r3, r5, r6);

// Construtores dos ouvintes, e a função que esvazia as listas do "Press START" ao sair dele.
REX_MIDASM_HOOK(GenrexForgetMenuReplies, (rex::u32 callback)) { Replies().Forget(callback); }
REX_MIDASM_AT(GenrexForgetMenuReplies, 0x8229E880, before, r3);
REX_MIDASM_HOOK(GenrexForgetMainMenuReplies, (rex::u32 callback)) { Replies().Forget(callback); }
REX_MIDASM_AT(GenrexForgetMainMenuReplies, 0x822B50F0, before, r3);
REX_MIDASM_HOOK(GenrexForgetStartMenuReplies, (rex::u32 callback)) { Replies().Forget(callback); }
REX_MIDASM_AT(GenrexForgetStartMenuReplies, 0x822C48F8, before, r3);
REX_MIDASM_HOOK(GenrexForgetBuildSelectionReplies, (rex::u32 callback)) {
  Replies().Forget(callback);
}
REX_MIDASM_AT(GenrexForgetBuildSelectionReplies, 0x822A1B78, before, r3);
REX_MIDASM_HOOK(GenrexEmptyStartMenuReplies, (rex::u32 callback)) { Replies().Forget(callback); }
REX_MIDASM_AT(GenrexEmptyStartMenuReplies, 0x8301B950, before, r3);

// Entrega (thread do jogo). Um gancho por leitor de genrex::kMenuReaders...
REX_MIDASM_HOOK(GenrexDeliverPopUpPage, (rex::u32 menu, PPCContext& ctx)) {
  DeliverMenuReplies(menu, ctx);
}
REX_MIDASM_AT(GenrexDeliverPopUpPage, 0x83077970, before, r3, ctx);
REX_MIDASM_HOOK(GenrexDeliverBaseMenu, (rex::u32 menu, PPCContext& ctx)) {
  DeliverMenuReplies(menu, ctx);
}
REX_MIDASM_AT(GenrexDeliverBaseMenu, 0x830AF068, before, r3, ctx);
REX_MIDASM_HOOK(GenrexDeliverSelectMenu, (rex::u32 menu, PPCContext& ctx)) {
  DeliverMenuReplies(menu, ctx);
}
REX_MIDASM_AT(GenrexDeliverSelectMenu, 0x830B6F50, before, r3, ctx);
REX_MIDASM_HOOK(GenrexDeliverResultPage, (rex::u32 menu, PPCContext& ctx)) {
  DeliverMenuReplies(menu, ctx);
}
REX_MIDASM_AT(GenrexDeliverResultPage, 0x830B75C0, before, r3, ctx);
REX_MIDASM_HOOK(GenrexDeliverNandSpaceMenu, (rex::u32 menu, PPCContext& ctx)) {
  DeliverMenuReplies(menu, ctx);
}
REX_MIDASM_AT(GenrexDeliverNandSpaceMenu, 0x830B8A18, before, r3, ctx);
REX_MIDASM_HOOK(GenrexDeliverSixChallengeMenu, (rex::u32 menu, PPCContext& ctx)) {
  DeliverMenuReplies(menu, ctx);
}
REX_MIDASM_AT(GenrexDeliverSixChallengeMenu, 0x830C3518, before, r3, ctx);
REX_MIDASM_HOOK(GenrexDeliverOptionMenu, (rex::u32 menu, PPCContext& ctx)) {
  DeliverMenuReplies(menu, ctx);
}
REX_MIDASM_AT(GenrexDeliverOptionMenu, 0x830E5840, before, r3, ctx);
REX_MIDASM_HOOK(GenrexDeliverEvoList, (rex::u32 menu, PPCContext& ctx)) {
  DeliverMenuReplies(menu, ctx);
}
REX_MIDASM_AT(GenrexDeliverEvoList, 0x830EAD78, before, r3, ctx);
REX_MIDASM_HOOK(GenrexDeliverUpgradeMenu, (rex::u32 menu, PPCContext& ctx)) {
  DeliverMenuReplies(menu, ctx);
}
REX_MIDASM_AT(GenrexDeliverUpgradeMenu, 0x830F61A8, before, r3, ctx);

// ...e um para cada ouvinte próprio: menu principal, "Press START" e seleção de poder.
REX_MIDASM_HOOK(GenrexDeliverMainMenu, (rex::u32 menu)) {
  DeliverReplies(menu + kMainMenuCallback, StoreMainMenuReply);
}
REX_MIDASM_AT(GenrexDeliverMainMenu, 0x830AABE0, before, r3);
REX_MIDASM_HOOK(GenrexDeliverStartMenu, (rex::u32 menu)) {
  DeliverReplies(menu + kStartMenuCallback, StoreStartMenuReply);
}
REX_MIDASM_AT(GenrexDeliverStartMenu, 0x83020E50, before, r3);
REX_MIDASM_HOOK(GenrexDeliverBuildSelection, (rex::u32 owner)) {
  DeliverReplies(owner + kBuildSelectionCallback, StoreBuildSelectionReply);
}
REX_MIDASM_AT(GenrexDeliverBuildSelection, 0x830BEBE8, before, r3);
