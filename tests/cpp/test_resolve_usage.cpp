// Rex-Recomp — autor: Jhowzxcv (https://github.com/Jhowzxcv)
// Testes de quem decide quais cópias da imagem para a memória podem ser puladas
// (gpu/xenos/resolve_usage.h, patches/rexglue-sdk/0010, D-031). Os endereços imitam os do jogo.
#include <algorithm>
#include <cstdint>
#include <cstdio>
#include <vector>

#include "gpu/xenos/resolve_usage.h"

static int g_failures = 0;
#define CHECK(cond)                                                     \
  do {                                                                  \
    if (!(cond)) {                                                      \
      std::printf("FALHA %s:%d: %s\n", __FILE__, __LINE__, #cond);      \
      ++g_failures;                                                     \
    }                                                                   \
  } while (0)

namespace {

struct Skipped {
  uint32_t start;
  int number;
};
using Usage = rex::gpu::ResolveUsage<Skipped>;

constexpr uint32_t kDepth[3] = {0x1CF30000, 0x1D070000, 0x1D1B0000};
constexpr uint32_t kDepthSize = 0x118000;
constexpr uint32_t kScreen = 0x1D660000;
constexpr uint32_t kScreenSize = 0x398000;

struct Memory {
  Usage usage;
  std::vector<Skipped> late;
  // Leituras em que a origem da cópia pulada já tinha outra coisa.
  int lost = 0;
  int number = 0;
  // O que a CPU escreveu por cima não pode ser estragado por uma cópia atrasada.
  bool overwritten_by_cpu = false;

  auto CopyLate() {
    return [this](const Skipped& skipped, bool is_source_lost) {
      if (overwritten_by_cpu) return false;
      if (is_source_lost) {
        ++lost;
      } else {
        late.push_back(skipped);
      }
      return true;
    };
  }
  // Devolve se a cópia foi pulada.
  bool Copy(uint32_t start, uint32_t length, bool is_depth = false, bool can_skip = true,
            bool losable = false) {
    ++number;
    usage.OnOverwrite(start, length, CopyLate());
    if (!usage.OnCopy(start, length, is_depth, can_skip, losable)) return false;
    usage.SetSkipped({start, number});
    return true;
  }
  void Read(uint32_t start, uint32_t length) { usage.OnRequest(start, length, CopyLate()); }
  // Quadros até a primeira cópia pulada, ou -1.
  int FramesUntilSkipped(uint32_t start, uint32_t length, int limit) {
    for (int i = 0; i < limit; ++i) {
      if (Copy(start, length)) return i;
    }
    return -1;
  }
};

void SkipsWhatIsNeverRead() {
  Memory memory;
  int skipped = 0;
  for (int frame = 0; frame < 200; ++frame) {
    for (uint32_t start : kDepth) skipped += memory.Copy(start, kDepthSize, true);
    // Leituras vizinhas não contam.
    memory.Read(kDepth[0] - 0x1000, 0x1000);
    memory.Read(kDepth[2] + kDepthSize, 0x1000);
  }
  // A primeira cópia não tem anterior; depois são necessárias 60 sem leitura.
  CHECK(skipped == 3 * (200 - 61));
  CHECK(memory.late.empty());
}

void CopiesWhatIsRead() {
  Memory memory;
  for (int frame = 0; frame < 500; ++frame) {
    CHECK(!memory.Copy(kScreen, kScreenSize));
    memory.Read(kScreen + 0x1000, 16);
  }
  CHECK(memory.late.empty());
}

void ReadOnceInAWhileIsNotSkipped() {
  Memory memory;
  for (int frame = 0; frame < 600; ++frame) {
    CHECK(!memory.Copy(kScreen, kScreenSize));
    if (frame % 50 == 0) memory.Read(kScreen, kScreenSize);
  }
}

void TellsTheTwoCopiesOfAFrameApart() {
  // O jogo copia a tela duas vezes, e só a segunda é mostrada.
  Memory memory;
  int first = 0, second = 0;
  for (int frame = 0; frame < 200; ++frame) {
    first += memory.Copy(kScreen, kScreenSize);
    second += memory.Copy(kScreen, kScreenSize);
    memory.Read(kScreen, kScreenSize);
  }
  CHECK(first == 200 - 60);
  CHECK(second == 0);
  CHECK(memory.late.empty());

  // Um quadro com uma cópia só: ela já tinha sido pulada, e é feita na leitura.
  CHECK(memory.Copy(kScreen, kScreenSize));
  memory.Read(kScreen, kScreenSize);
  CHECK(memory.late.size() == 1);
  CHECK(memory.late[0].number == memory.number);
}

void DoesSkippedCopiesLateOnce() {
  Memory memory;
  CHECK(memory.FramesUntilSkipped(kDepth[0], kDepthSize, 100) == 61);
  memory.Read(kDepth[0] + kDepthSize - 1, 1);
  CHECK(memory.late.size() == 1);
  CHECK(memory.late[0].start == kDepth[0] && memory.late[0].number == memory.number);
  memory.Read(kDepth[0], kDepthSize);
  CHECK(memory.late.size() == 1);
}

void EveryMistakeMakesItMoreCareful() {
  Memory memory;
  CHECK(memory.FramesUntilSkipped(kDepth[0], kDepthSize, 100) == 61);
  memory.Read(kDepth[0], kDepthSize);
  // A primeira cópia depois de uma leitura tem o próprio histórico, por isso o 1 a mais.
  CHECK(memory.FramesUntilSkipped(kDepth[0], kDepthSize, 1000) == 60 * 8 + 1);
  memory.Read(kDepth[0], kDepthSize);
  CHECK(memory.FramesUntilSkipped(kDepth[0], kDepthSize, 5000) == 60 * 8 * 8 + 1);
}

void PartialOverwriteKeepsTheRest() {
  Memory memory;
  CHECK(memory.FramesUntilSkipped(kDepth[0], kDepthSize, 100) == 61);
  const int skipped = memory.number;
  // Só metade é coberta: a outra ainda pode ser lida, então a cópia pulada vem antes.
  memory.Copy(kDepth[0] + kDepthSize / 2, kDepthSize);
  CHECK(memory.late.size() == 1 && memory.late[0].number == skipped);
  // Uma cópia maior cobre tudo.
  Memory other;
  CHECK(other.FramesUntilSkipped(kDepth[0], kDepthSize, 100) == 61);
  other.Copy(kDepth[0] - 0x1000, kDepthSize + 0x2000);
  CHECK(other.late.empty());
}

void DoesNotDestroyWhatTheCPUWrote() {
  Memory memory;
  CHECK(memory.FramesUntilSkipped(kDepth[0], kDepthSize, 100) == 61);
  memory.overwritten_by_cpu = true;
  memory.Read(kDepth[0], kDepthSize);
  CHECK(memory.late.empty());
  memory.overwritten_by_cpu = false;
  memory.Read(kDepth[0], kDepthSize);
  CHECK(memory.late.empty());
}

void CopiesBeforeTheSourceChanges() {
  Memory memory;
  CHECK(memory.FramesUntilSkipped(kDepth[0], kDepthSize, 100) == 61);
  CHECK(memory.FramesUntilSkipped(kDepth[1], kDepthSize, 100) == 61);
  const auto change = [&](uint32_t start) {
    memory.usage.OnSourceChange([&](const Skipped& skipped) { return skipped.start == start; },
                                memory.CopyLate());
  };
  change(kScreen);
  CHECK(memory.late.empty());
  change(kDepth[1]);
  CHECK(memory.late.size() == 1 && memory.late[0].start == kDepth[1]);
  // Uma vez só, e a leitura encontra a cópia já feita. Isso não é um engano.
  change(kDepth[1]);
  memory.Read(kDepth[1], kDepthSize);
  CHECK(memory.late.size() == 1);
  CHECK(memory.FramesUntilSkipped(kDepth[1], kDepthSize, 100) == 61);
  // A outra continua pulada.
  memory.Read(kDepth[0], kDepthSize);
  CHECK(memory.late.size() == 2 && memory.late[1].start == kDepth[0]);
}

void LostSourcesAreCopiedNowAndThen() {
  // A profundidade da cena: o jogo sempre desenha por cima dela depois de copiar.
  Memory memory;
  const auto is_depth = [](const Skipped& skipped) { return skipped.start == kDepth[0]; };
  int age = 0, oldest = 0, copied = 0;
  for (int frame = 0; frame < 61 + 16 * 10; ++frame) {
    if (memory.Copy(kDepth[0], kDepthSize, true, true, true)) {
      CHECK(memory.usage.HasSkippedCopies());
      ++age;
    } else {
      age = 0;
      if (frame >= 61) ++copied;
    }
    oldest = std::max(oldest, age);
    memory.usage.OnSourceLost(is_depth);
    CHECK(!memory.usage.HasSkippedCopies());
    // Perdida é perdida: mudar de novo não pode copiar.
    memory.usage.OnSourceChange(is_depth, memory.CopyLate());
  }
  CHECK(oldest == 15);
  CHECK(copied == 10);
  CHECK(memory.late.empty() && !memory.lost);

  // A leitura inesperada não copia o que já é outra coisa, e a próxima cópia é feita.
  CHECK(memory.Copy(kDepth[0], kDepthSize, true, true, true));
  memory.usage.OnSourceLost(is_depth);
  memory.Read(kDepth[0], kDepthSize);
  CHECK(memory.late.empty() && memory.lost == 1);
  for (int frame = 0; frame < 60 * 8 + 1; ++frame) {
    CHECK(!memory.Copy(kDepth[0], kDepthSize, true, true, true));
  }
  CHECK(memory.Copy(kDepth[0], kDepthSize, true, true, true));
  // Antes de se perder, a cópia ainda pode ser feita.
  memory.Read(kDepth[0], kDepthSize);
  CHECK(memory.late.size() == 1 && memory.lost == 1);
}

void DepthAndColorHaveTheirOwnHistory() {
  Memory memory;
  for (int i = 0; i < 100; ++i) memory.Copy(kScreen, kScreenSize, true);
  CHECK(memory.Copy(kScreen, kScreenSize, true));
  CHECK(!memory.Copy(kScreen, kScreenSize, false));
}

void WhatCannotBeSkippedIsNeverLate() {
  Memory memory;
  for (int i = 0; i < 200; ++i) CHECK(!memory.Copy(kScreen, kScreenSize, false, false));
  memory.Read(0, 0x20000000);
  CHECK(memory.late.empty());
}

void RequestsOfTheWholeMemoryAndItsEnd() {
  Memory memory;
  constexpr uint32_t kLast = 0x20000000 - kDepthSize;
  CHECK(memory.FramesUntilSkipped(kLast, kDepthSize, 100) == 61);
  CHECK(memory.FramesUntilSkipped(kDepth[0], kDepthSize, 100) == 61);
  memory.Read(0, 0x20000000);
  CHECK(memory.late.size() == 2);
}

void ClearForgetsEverything() {
  Memory memory;
  CHECK(memory.FramesUntilSkipped(kDepth[0], kDepthSize, 100) == 61);
  memory.usage.Clear();
  memory.Read(kDepth[0], kDepthSize);
  CHECK(memory.late.empty());
  CHECK(memory.FramesUntilSkipped(kDepth[0], kDepthSize, 100) == 61);
}

}  // namespace

int main() {
  SkipsWhatIsNeverRead();
  CopiesWhatIsRead();
  ReadOnceInAWhileIsNotSkipped();
  TellsTheTwoCopiesOfAFrameApart();
  DoesSkippedCopiesLateOnce();
  EveryMistakeMakesItMoreCareful();
  PartialOverwriteKeepsTheRest();
  DoesNotDestroyWhatTheCPUWrote();
  CopiesBeforeTheSourceChanges();
  LostSourcesAreCopiedNowAndThen();
  DepthAndColorHaveTheirOwnHistory();
  WhatCannotBeSkippedIsNeverLate();
  RequestsOfTheWholeMemoryAndItsEnd();
  ClearForgetsEverything();
  if (g_failures) return 1;
  std::printf("ok: resolve_usage\n");
  return 0;
}
