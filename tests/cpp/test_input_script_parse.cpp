// Rex-Recomp — autor: Jhowzxcv (https://github.com/Jhowzxcv)
// Testes do analisador do roteiro de entrada (src/genrex_input_script_parse.h).
#include <cstdio>
#include <string>

#include "genrex_input_script_parse.h"

static int g_failures = 0;
#define CHECK(cond)                                                     \
  do {                                                                  \
    if (!(cond)) {                                                      \
      std::printf("FALHA %s:%d: %s\n", __FILE__, __LINE__, #cond);      \
      ++g_failures;                                                     \
    }                                                                   \
  } while (0)

using genrex::script::Parse;
using genrex::script::StateAt;

static void TestPressAndTiming() {
  auto r = Parse(
      "# abertura\n"
      "10 0.2 press START\n"
      "+1.5 0.2 press a+B   # relativo ao anterior\n"
      "\n"
      "20 2 stick L 0 32767\n"
      "20.5 1 trigger R 255\n");
  CHECK(r.error.empty());
  CHECK(r.events.size() == 4);
  CHECK(r.events[1].start == 11.5);
  CHECK(r.events[1].buttons == (0x1000 | 0x2000));
  CHECK(r.events[1].line == 3);
  CHECK(r.events[1].text == "+1.5 0.2 press a+B");
  CHECK(StateAt(r.events, 9.99).buttons == 0);
  CHECK(StateAt(r.events, 10.0).buttons == 0x0010);
  CHECK(StateAt(r.events, 10.2).buttons == 0);  // fim exclusivo
  CHECK(StateAt(r.events, 11.6).buttons == 0x3000);
  auto s = StateAt(r.events, 20.6);
  CHECK(s.thumb_lx == 0 && s.thumb_ly == 32767);
  CHECK(s.right_trigger == 255 && s.left_trigger == 0);
  CHECK(StateAt(r.events, 22.0).thumb_ly == 0);
}

static void TestOverlapCombines() {
  auto r = Parse("0 5 press A\n1 1 press X\n");
  CHECK(r.error.empty());
  CHECK(StateAt(r.events, 1.5).buttons == (0x1000 | 0x4000));
  CHECK(StateAt(r.events, 3.0).buttons == 0x1000);
}

static void TestErrors() {
  CHECK(Parse("5 0.2 press Z\n").error == "linha 1: botão desconhecido: Z");
  CHECK(!Parse("x 0.2 press A\n").error.empty());
  CHECK(!Parse("1 0 press A\n").error.empty());   // duração zero
  CHECK(!Parse("1 1 stick L 0 40000\n").error.empty());
  CHECK(!Parse("1 1 trigger R 300\n").error.empty());
  CHECK(!Parse("1 1 jump\n").error.empty());
  CHECK(!Parse("nan 1 press A\n").error.empty());     // revisão do Codex: NaN/inf
  CHECK(!Parse("1 inf press A\n").error.empty());
  CHECK(!Parse("1e308 1e308 press A\n").error.empty());  // início + duração estoura
  auto r = Parse("1 1 press A\n2 1 voar\n");
  CHECK(!r.error.empty() && r.events.empty());     // erro descarta tudo
  CHECK(Parse("").events.empty() && Parse("").error.empty());
}

static void TestMissionSplit() {
  auto r = Parse("30 1 press START\n+5 1 press A\nmission\n+2 1 press X\n");
  CHECK(r.error.empty());
  CHECK(r.opening == 2 && r.events.size() == 3);
  CHECK(r.events[2].start == 2.0);  // relativo à carga, não ao último evento da abertura
  std::vector<genrex::script::Event> opening(r.events.begin(), r.events.begin() + 2);
  auto at = [&](double t) {
    return StateAt(opening, genrex::script::OpeningTime(opening, t)).buttons;
  };
  CHECK(at(0.0) == 0 && at(30.5) == 0x0010 && at(35.5) == 0x1000 && at(38.0) == 0);
  CHECK(at(40.5) == 0x0010 && at(45.5) == 0x1000);  // recomeça 4 s depois do fim (36 s)
  CHECK(at(140.5) == 0x0010);
  CHECK(!Parse("mission\n1 1 press A\n").error.empty());
  CHECK(!Parse("1 1 press A\nmission\nmission\n").error.empty());
  CHECK(Parse("1 1 press A\n").opening == 0);
}

int main() {
  TestMissionSplit();
  TestPressAndTiming();
  TestOverlapCombines();
  TestErrors();
  if (g_failures) {
    std::printf("%d falha(s)\n", g_failures);
    return 1;
  }
  std::printf("ok: analisador do roteiro\n");
  return 0;
}
