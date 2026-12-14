// Rex-Recomp — autor: Jhowzxcv (https://github.com/Jhowzxcv)
// genrex - ReXGlue Recompiled Project

#include "generated/default/genrex_funcs.h"

#include <algorithm>
#include <cstddef>

#include <rex/kernel/guest_memory.h>
#include <rex/kernel/memory_view.h>
#include <rex/kernel/title_runtime.h>
#include <rex/logging/log_category.h>
#include <rex/ppc/call.h>
#include <rex/ppc/midasm.h>

#include "genrex_crash_dump.h"

namespace {

constexpr rex::u32 kStatusUserApc = 0xC0;

rex::u32 LoadGuestU32(rex::u32 address) {
  auto* memory = REX_GUEST_MEMORY();
  if (!memory) {
    return 0;
  }
  auto value = memory->Load<rex::be_u32>(address);
  return value ? static_cast<rex::u32>(*value) : 0;
}

}  // namespace

// D-016: o gerenciador de conquistas (criado em sub_82F1FDF0 com operator new,
// 0x7C bytes) guarda um XOVERLAPPED em +0x58 que o jogo nunca zera; só preenche
// o hEvent. O bloco vem reciclado do heap e +0x68 (pCompletionRoutine) herda o
// cabeçalho de um bloco liberado (0x34). A cada XUserWriteAchievements o runtime
// enfileira esse "rotina" como APC; o APC acorda a thread principal no meio da
// espera alertável pelo job de render (sub_82314E00), que sai como se o job
// tivesse terminado. As threads se desencontram e o render passa a ler modelos
// já destruídos (crashes em sub_82FC8590 / sub_8225BFC8 depois de lutas).
// Zerar o XOVERLAPPED na criação reproduz a memória nova do console: o jogo não
// usa rotina de conclusão e nenhum APC é enfileirado.
REX_MIDASM_HOOK(GenrexZeroAchievementOverlapped, (rex::u32 block)) {
  constexpr rex::u32 kOverlappedOffset = 0x58;
  constexpr rex::u32 kOverlappedSize = 0x1C;
  auto* memory = REX_GUEST_MEMORY();
  if (!block || !memory) {
    return;
  }
  if (auto span = memory->GetWritableSpan(block + kOverlappedOffset, kOverlappedSize)) {
    std::fill(span->begin(), span->end(), std::byte{0});
  } else {
    REXSYS_WARN("Rex-Recomp: XOVERLAPPED das conquistas em {:08X} não é gravável",
                block + kOverlappedOffset);
  }
}
REX_MIDASM_AT(GenrexZeroAchievementOverlapped, 0x82F1FE18, before, r3);

// Vigia: WaitForSingleObjectEx do guest (sub_82449B98) devolve STATUS_USER_APC
// quando um APC interrompe uma espera alertável. Neste jogo isso quebra a
// sincronia entre threads (ver D-016), então cada ocorrência fica no log com o
// chamador (LR salvo no quadro de 128 bytes) e o handle.
REX_MIDASM_HOOK(GenrexWarnUserApcWait, (rex::u32 status, rex::u32 handle, PPCContext& ctx)) {
  // Crash de teste do dump (D-017): esta espera roda o tempo todo nas threads do
  // jogo; ler o endereço guest 0 sem checagem dá o mesmo "unhandled title read"
  // dos crashes reais.
  if (genrex::TakeCrashTestRequest()) {
    REXSYS_WARN("Rex-Recomp: crash de teste — lendo o endereço guest 0");
    const auto view = REX_GUEST_MEMORY()->GetView();
    [[maybe_unused]] volatile rex::u32 sink =
        *reinterpret_cast<volatile const rex::u32*>(view.TranslateVirtual<const rex::u8*>(0));
  }
  if (status != kStatusUserApc) {
    return;
  }
  const rex::u32 frame = ctx.r1.u32 + rex::ppc::kRedZone;
  REXSYS_WARN("Rex-Recomp: espera alertável interrompida por APC: handle {:08X}, chamador {:08X}",
              handle, LoadGuestU32(frame + 128 - 8));
}
REX_MIDASM_AT(GenrexWarnUserApcWait, 0x82449BF4, before, r3, r31, ctx);
