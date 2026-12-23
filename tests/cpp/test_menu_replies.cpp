// Rex-Recomp — autor: Jhowzxcv (https://github.com/Jhowzxcv)
// Testes da fila de respostas dos menus em Flash (src/genrex_menu_replies.h, D-036).
#include "genrex_menu_replies.h"

#include <atomic>
#include <cstdio>
#include <string>
#include <thread>

namespace {

int g_failures = 0;

void Check(bool ok, const char* what) {
  if (!ok) {
    std::printf("FALHA: %s\n", what);
    ++g_failures;
  }
}

constexpr std::uint32_t kPause = 0x43E3EECC;
constexpr std::uint32_t kOther = 0x43E4EECC;

void OrderAndOwner() {
  genrex::MenuReplyQueue queue;
  Check(queue.Take(kPause).empty(), "menu sem resposta devolve vazio");
  queue.Post(kPause, {"playsound", "UI_Confirm"});
  queue.Post(kOther, {"select", "2"});
  queue.Post(kPause, {"select", "0"});
  const auto taken = queue.Take(kPause);
  Check(taken.size() == 2 && taken[0] == genrex::MenuReply{"playsound", "UI_Confirm"} &&
            taken[1] == genrex::MenuReply{"select", "0"},
        "respostas na ordem de chegada, com o argumento certo");
  Check(queue.Take(kPause).empty(), "cada resposta sai uma vez só");
  Check(queue.Take(kOther).size() == 1, "um menu não leva a resposta do outro");
}

void ForgetsDeadMenu() {
  genrex::MenuReplyQueue queue;
  queue.Post(kPause, {"select", "0"});
  queue.Post(kOther, {"select", "1"});
  queue.Forget(kPause);
  Check(queue.Take(kPause).empty(), "menu novo no mesmo endereço não herda respostas");
  Check(queue.Take(kOther).size() == 1, "esquecer um menu não mexe nos outros");
}

// A corrida do P-009: uma thread responde enquanto a outra lê sem parar.
void NothingLostAcrossThreads() {
  constexpr int kReplies = 200000;
  genrex::MenuReplyQueue queue;
  std::atomic<bool> done{false};
  std::thread menu([&] {
    for (int i = 0; i < kReplies; ++i) {
      queue.Post(kPause, {"select", std::to_string(i)});
    }
    done = true;
  });
  int next = 0;
  bool in_order = true;
  const auto drain = [&] {
    for (const auto& reply : queue.Take(kPause)) {
      in_order = in_order && reply.name == "select" && reply.argument == std::to_string(next);
      ++next;
    }
  };
  while (!done) {
    drain();
  }
  menu.join();
  drain();
  Check(next == kReplies, "nenhuma resposta se perde entre as threads");
  Check(in_order, "nome e argumento chegam juntos e em ordem");
}

void OnlyOuterReaderReceives() {
  Check(genrex::CalledByMenuReader(0x830B7074), "BaseMenu chamado pelo SelectMenu");
  Check(genrex::CalledByMenuReader(0x830E5C38), "SelectMenu chamado pelo OptionMenu");
  Check(genrex::CalledByMenuReader(0x830F630C), "SelectMenu chamado pelo UpgradeMenu");
  Check(!genrex::CalledByMenuReader(0x830B2210), "leitor chamado pela máquina de estados");
  Check(!genrex::CalledByMenuReader(0), "sem endereço de retorno");
}

}  // namespace

int main() {
  OrderAndOwner();
  ForgetsDeadMenu();
  NothingLostAcrossThreads();
  OnlyOuterReaderReceives();
  if (g_failures) {
    return 1;
  }
  std::printf("test_menu_replies: ok\n");
  return 0;
}
