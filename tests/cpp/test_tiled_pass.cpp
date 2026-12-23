// Rex-Recomp — autor: Jhowzxcv (https://github.com/Jhowzxcv)
// Testes de quem decide quando as faixas da imagem são desenhadas de uma vez só
// (gpu/xenos/tiled_pass.h, patches/rexglue-sdk/0005, D-026). Os pacotes imitam os do jogo:
// 1280x720 em 3 faixas, 2 bits por faixa nas máscaras.
#include <cstdint>
#include <cstdio>
#include <functional>

#include "gpu/xenos/tiled_pass.h"

static int g_failures = 0;
#define CHECK(cond)                                                     \
  do {                                                                  \
    if (!(cond)) {                                                      \
      std::printf("FALHA %s:%d: %s\n", __FILE__, __LINE__, #cond);      \
      ++g_failures;                                                     \
    }                                                                   \
  } while (0)

using rex::gpu::TiledPass;
using Draw = TiledPass::DrawAction;
using Copy = TiledPass::CopyAction;

namespace {

constexpr uint64_t kAll = UINT64_MAX;
constexpr uint64_t kNoTile = 0xFFFFFFFF;
constexpr uint64_t kSelect[3] = {0x80000003, 0xC, 0x30};
constexpr uint64_t kOnly[3] = {0x3, 0xC, 0x30};
constexpr uint64_t kEvery = 0x8000003F;
constexpr TiledPass::Surface kSurface = {0x14020500, 0x400, 0};
constexpr TiledPass::Window kWindows[3] = {{0, 0, 0x01000500},
                                           {0x7F000000, 0x01000000, 0x02000500},
                                           {0x7E000000, 0x02000000, 0x02D00500}};
constexpr TiledPass::Window kWholeTile = {0, 0, 0x20002000};
constexpr uint32_t kFinalCopy[3] = {0x1CA88000, 0x1CBC8000, 0x1CD08000};
constexpr uint32_t kDepthCopy[3] = {0x1CF30000, 0x1D070000, 0x1D1B0000};
constexpr uint32_t kRows[4] = {0, 256, 512, 720};

struct Pass {
  TiledPass tiles;
  bool allowed = true;
  int merged = 0, skipped = 0, normal = 0;
  int from_merged = 0, every_tile = 0, copies_skipped = 0;

  // O que um quadro diferente do normal muda.
  std::function<void(int tile)> in_the_middle;
  bool clears_first_tile = true;
  bool direct_copies = true;
  bool tile_heights = true;
  TiledPass::Surface surface = kSurface;
  TiledPass::Clear clear = {0xFFFFFF00, 0};

  void SetWindows() {
    for (int i = 0; i < 3; ++i) {
      for (uint32_t r = 0; r < 3; ++r) {
        tiles.OnPredicatedRegister(kOnly[i], TiledPass::kWindowRegister + r, kWindows[i][r]);
      }
    }
  }
  void SetDestinations(const uint32_t (&destinations)[3]) {
    for (int i = 0; i < 3; ++i) {
      tiles.OnPredicatedRegister(kOnly[i], TiledPass::kCopyDestBaseRegister, destinations[i]);
    }
  }
  Draw OnDraw(uint64_t mask, const TiledPass::Window& window) {
    const Draw action = tiles.OnDraw(mask, surface, window, allowed);
    ++(action == Draw::kMerged ? merged : action == Draw::kSkip ? skipped : normal);
    return action;
  }
  void Done(int tile, bool clears) {
    TiledPass::ResolveResult result;
    result.succeeded = true;
    result.copied_directly = direct_copies;
    result.clears_depth = result.clears_color = clears;
    result.rectangle = {0, 0, 1280, tile_heights ? kRows[tile + 1] - kRows[tile] : 8};
    result.clear = clear;
    tiles.OnCopyDone(result);
  }
  void OnCopy(uint64_t mask, int tile, uint32_t destination, bool clears) {
    const Copy action = tiles.OnCopy(mask, surface, kWindows[tile], destination, clears);
    if (action == Copy::kSkip) {
      ++copies_skipped;
    } else if (action == Copy::kEveryTileFromMerged) {
      ++every_tile;
      for (int i = 0; i < 3; ++i) Done(i, clears);
    } else {
      from_merged += action == Copy::kFromMerged;
      Done(tile, clears);
    }
  }
  // Limpeza no meio da imagem: um desenho por faixa, com o mesmo estado.
  void ClearInTheMiddle(int tile) {
    for (int i = 0; i < 3; ++i) {
      if (i == tile) {
        OnDraw(kOnly[i], kWholeTile);
      } else if (tiles.OnRejectedDraw(kOnly[i], false)) {
        OnDraw(kOnly[i], kWholeTile);
      }
    }
  }
  // Um quadro como o da selva: limpeza, 5 desenhos, cópia da profundidade, 4 desenhos e a final.
  void Frame() {
    merged = skipped = normal = from_merged = every_tile = copies_skipped = 0;
    for (int tile = 0; tile < 3; ++tile) {
      tiles.OnBinSelect(kSelect[tile]);
      SetWindows();
      SetDestinations(kDepthCopy);
      if (tile == 0 && clears_first_tile) OnDraw(kOnly[0], kWholeTile);
      for (int i = 0; i < 5; ++i) OnDraw(tile ? kEvery : kNoTile, kWindows[tile]);
      OnCopy(kAll, tile, kDepthCopy[tile], false);
      if (in_the_middle) in_the_middle(tile);
      for (int i = 0; i < 4; ++i) OnDraw(kAll, kWindows[tile]);
      SetDestinations(kFinalCopy);
      for (int i = 0; i < 3; ++i) {
        if (i == tile) {
          OnCopy(kOnly[i], tile, kFinalCopy[tile], true);
        } else {
          CHECK(!tiles.OnRejectedDraw(kOnly[i], true));
        }
      }
    }
    tiles.OnBinSelect(kNoTile);
  }
  bool FrameWasMerged() const { return merged && skipped == 18 && !normal; }
  // Um quadro para aprender e outro que já deveria sair junto.
  const char* FailureOfTwoFrames() {
    Frame();
    CHECK(!merged && !skipped && !from_merged);
    const char* failure = tiles.GetFailure();
    Frame();
    CHECK(FrameWasMerged() == (failure == nullptr));
    return failure;
  }
};

void TestMergesAfterLearning() {
  Pass pass;
  CHECK(pass.FailureOfTwoFrames() == nullptr);
  CHECK(pass.merged == 10);
  CHECK(pass.every_tile == 1 && pass.copies_skipped == 2 && pass.from_merged == 3);
  CHECK(pass.tiles.GetImageHeight() == 720);
  CHECK(pass.tiles.GetInitialContents().depth == 0xFFFFFF00);
  CHECK(pass.tiles.GetMergedPassCount() == 1 && pass.tiles.GetFailedMergeCount() == 0);
}

void TestClearInTheMiddle() {
  Pass pass;
  pass.in_the_middle = [&](int tile) { pass.ClearInTheMiddle(tile); };
  pass.Frame();
  CHECK(pass.tiles.GetFailure() == nullptr);
  pass.Frame();
  // As 3 limpezas saem na faixa 1; nas outras, a delas também é pulada.
  CHECK(pass.merged == 13 && pass.skipped == 20 && !pass.normal);
  CHECK(pass.tiles.GetFailedMergeCount() == 0);
  // Aparecer e sumir de um quadro para o outro não atrapalha.
  pass.in_the_middle = nullptr;
  pass.Frame();
  CHECK(pass.FrameWasMerged() && pass.tiles.GetFailedMergeCount() == 0);
}

void TestAreas() {
  Pass pass;
  pass.Frame();
  int checked = 0;
  pass.in_the_middle = [&](int tile) {
    if (tile) return;
    const auto all = pass.tiles.GetMergedArea(kEvery, kWindows[0]);
    CHECK(all.is_of_image && all.scissor.top == 0 && all.scissor.bottom == 720);
    CHECK(all.scissor.left == 0 && all.scissor.right == 1280);
    const auto last = pass.tiles.GetMergedArea(0x3C, kWindows[0]);
    CHECK(last.is_of_image && last.scissor.top == 256 && last.scissor.bottom == 720);
    for (int i = 0; i < 3; ++i) {
      const auto own = pass.tiles.GetMergedArea(kOnly[i], kWholeTile);
      CHECK(!own.is_of_image && own.first_row == kRows[i] && own.end_row == kRows[i + 1]);
    }
    // Recorte de um pedaço que só existe na faixa 2.
    const TiledPass::Window scissors[3] = {
        {0, 0, 0}, {0x7F000000, 0x01400064, 0x018000C8}, {0x7E000000, 0, 0}};
    for (int i = 0; i < 3; ++i) {
      for (uint32_t r = 0; r < 3; ++r) {
        pass.tiles.OnPredicatedRegister(kOnly[i], TiledPass::kWindowRegister + r, scissors[i][r]);
      }
    }
    const auto part = pass.tiles.GetMergedArea(kEvery, scissors[0]);
    CHECK(part.is_of_image && part.scissor.left == 100 && part.scissor.right == 200);
    CHECK(part.scissor.top == 320 && part.scissor.bottom == 384);
    pass.SetWindows();
    ++checked;
  };
  pass.Frame();
  CHECK(checked == 1 && pass.tiles.GetFailedMergeCount() == 0);
}

void TestRefuses() {
  {
    Pass pass;
    pass.clears_first_tile = false;
    CHECK(pass.FailureOfTwoFrames() != nullptr);
  }
  {
    Pass pass;
    pass.direct_copies = false;
    CHECK(pass.FailureOfTwoFrames() != nullptr);
  }
  {
    Pass pass;
    pass.tile_heights = false;  // a cópia final não limpa a faixa inteira
    CHECK(pass.FailureOfTwoFrames() != nullptr);
  }
  {
    Pass pass;  // estado que só existe numa faixa
    pass.in_the_middle = [&](int) { pass.tiles.OnPredicatedRegister(kOnly[1], 0x2200, 1); };
    CHECK(pass.FailureOfTwoFrames() != nullptr);
  }
  {
    Pass pass;  // desenho só na faixa 2, que a faixa 1 não viu
    pass.in_the_middle = [&](int tile) {
      if (tile == 1) pass.OnDraw(kOnly[1], kWholeTile);
    };
    CHECK(pass.FailureOfTwoFrames() != nullptr);
  }
  {
    Pass pass;  // coordenadas da faixa num desenho para todas
    pass.in_the_middle = [&](int) { pass.OnDraw(kAll, kWholeTile); };
    CHECK(pass.FailureOfTwoFrames() != nullptr);
  }
  {
    Pass pass;  // desligado nas configurações: o aprendizado segue, a junção não
    pass.allowed = false;
    pass.Frame();
    pass.Frame();
    CHECK(!pass.merged && !pass.skipped && !pass.from_merged && !pass.every_tile);
  }
}

void TestWaitsAfterAWrongFrame() {
  Pass pass;
  pass.Frame();
  pass.in_the_middle = [&](int) { pass.OnDraw(kAll, kWholeTile); };
  pass.Frame();
  CHECK(pass.tiles.GetFailedMergeCount() == 1 && pass.tiles.GetMergeFailure());
  pass.in_the_middle = nullptr;
  int until_merged = 0;
  do {
    pass.Frame();
    ++until_merged;
  } while (!pass.merged && until_merged < 1000);
  CHECK(until_merged == 65);
}

void TestSurfaceChange() {
  Pass pass;
  pass.Frame();
  pass.surface.color_info = 0x123;  // outra imagem: aprende de novo antes de juntar
  pass.Frame();
  CHECK(!pass.merged && pass.tiles.GetFailedMergeCount() == 0);
  pass.Frame();
  CHECK(pass.FrameWasMerged());
  pass.surface = kSurface;  // a primeira continua conhecida
  pass.Frame();
  CHECK(pass.FrameWasMerged());
}

void TestOutsideOfTiles() {
  Pass pass;
  CHECK(pass.OnDraw(kAll, kWholeTile) == Draw::kNormal);
  CHECK(!pass.tiles.OnRejectedDraw(kOnly[1], false));
  pass.tiles.OnRejectedPacket();
  pass.Frame();
  CHECK(pass.OnDraw(kAll, kWholeTile) == Draw::kNormal);
  pass.Frame();
  CHECK(pass.FrameWasMerged());
  CHECK(pass.OnDraw(kAll, kWholeTile) == Draw::kNormal);
}

}  // namespace

int main() {
  TestMergesAfterLearning();
  TestClearInTheMiddle();
  TestAreas();
  TestRefuses();
  TestWaitsAfterAWrongFrame();
  TestSurfaceChange();
  TestOutsideOfTiles();
  std::printf("%s: %d falha(s)\n", g_failures ? "FALHOU" : "ok", g_failures);
  return g_failures ? 1 : 0;
}
