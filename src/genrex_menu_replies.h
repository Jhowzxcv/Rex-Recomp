// Rex-Recomp — autor: Jhowzxcv (https://github.com/Jhowzxcv)
// Fila das respostas dos menus em Flash (D-036). Sem dependência do SDK, para ser testada
// sozinha em tests/cpp/test_menu_replies.cpp.
#pragma once

#include <cstddef>
#include <cstdint>
#include <mutex>
#include <string>
#include <unordered_map>
#include <utility>
#include <vector>

namespace genrex {

struct MenuReply {
  std::string name;
  std::string argument;
  bool operator==(const MenuReply&) const = default;
};

// Guarda cada resposta inteira (nome e argumento juntos) até o menu dono dela ler. A chave é o
// endereço do FlashCallback do menu na memória do jogo.
class MenuReplyQueue {
 public:
  void Post(std::uint32_t callback, MenuReply reply) {
    std::lock_guard lock(mutex_);
    replies_[callback].push_back(std::move(reply));
  }

  // Todas as respostas do menu, na ordem em que chegaram. Depois disso a fila dele está vazia.
  std::vector<MenuReply> Take(std::uint32_t callback) {
    std::lock_guard lock(mutex_);
    const auto found = replies_.find(callback);
    if (found == replies_.end()) {
      return {};
    }
    auto taken = std::move(found->second);
    replies_.erase(found);
    return taken;
  }

  // Um menu novo pode nascer no endereço de um que já morreu: não herda as respostas dele.
  void Forget(std::uint32_t callback) {
    std::lock_guard lock(mutex_);
    replies_.erase(callback);
  }

 private:
  std::mutex mutex_;
  std::unordered_map<std::uint32_t, std::vector<MenuReply>> replies_;
};

// Funções do jogo que leem as respostas (o método +4C de BehaviourBaseMenu e dos menus
// derivados), com o fim de cada uma.
struct MenuReader {
  std::uint32_t begin;
  std::uint32_t end;
};
inline constexpr MenuReader kMenuReaders[] = {
    {0x83077970, 0x83077A60},  // BehaviourPopUpPage
    {0x830AF068, 0x830AF548},  // BehaviourBaseMenu
    {0x830B6F50, 0x830B7080},  // BehaviourSelectMenu (pausa)
    {0x830B75C0, 0x830B7990},  // BehaviourResultPage
    {0x830B8A18, 0x830B8A20},  // BehaviourNandSpaceMenu
    {0x830C3518, 0x830C3BE0},  // BehaviourSixChallengeMenu
    {0x830E5840, 0x830E5C40},  // BehaviourOptionMenu
    {0x830EAD78, 0x830EAF18},  // BehaviourEvoList
    {0x830F61A8, 0x830F6328},  // BehaviourUpgradeMenu
};

// Um leitor derivado chama o da classe-mãe no meio da leitura. Entregar ali mostraria à mãe uma
// resposta que o derivado ainda não viu; ela a descartaria. Só o leitor de fora recebe.
constexpr bool CalledByMenuReader(std::uint32_t return_address) {
  for (const auto& reader : kMenuReaders) {
    if (return_address > reader.begin && return_address <= reader.end) {
      return true;
    }
  }
  return false;
}

}  // namespace genrex
