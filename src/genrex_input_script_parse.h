// Rex-Recomp — autor: Jhowzxcv (https://github.com/Jhowzxcv)
// genrex - analisador do roteiro de entrada (sem dependência do SDK, testável sozinho).
//
// Uma linha por evento:   <início_s> <duração_s> <ação> [argumentos]   # comentário
//   press   <BOTÃO>[+BOTÃO...]       A B X Y START BACK LB RB LS RS UP DOWN LEFT RIGHT GUIDE
//   stick   <L|R> <x> <y>            -32768..32767 (y positivo = para cima)
//   trigger <L|R> <0..255>
// O início é absoluto (segundos desde que o driver iniciou) ou relativo ao início do
// evento anterior com "+", ex.: "+1.5 0.2 press A". Eventos ativos ao mesmo tempo
// se combinam (botões somam; eixo e gatilho ficam com o último evento ativo).
//
// Uma linha só com "mission" divide o roteiro: o que vem antes é a abertura (menus), repetida
// até o jogo mandar carregar uma missão; o que vem depois conta o tempo a partir da carga.
#pragma once

#include <algorithm>
#include <cctype>
#include <cmath>
#include <charconv>
#include <cstdint>
#include <format>
#include <sstream>
#include <string>
#include <string_view>
#include <vector>

#include <rex/hid/pad.h>

namespace genrex::script {

struct Event {
  double start = 0.0;
  double duration = 0.0;
  std::uint16_t buttons = 0;
  int axis = -1;          // 0 = LX/LY, 1 = RX/RY, 2 = LT, 3 = RT
  std::int32_t x = 0, y = 0;
  int line = 0;
  std::string text;
};

struct ParseResult {
  std::vector<Event> events;
  std::string error;  // vazio = ok
  size_t opening = 0;  // eventos antes de "mission" (0 = roteiro sem divisão)
};

inline std::uint16_t ButtonBit(std::string_view name) {
  struct Entry { std::string_view name; std::uint16_t bit; };
  static constexpr Entry kButtons[] = {
      {"UP", 0x0001},    {"DOWN", 0x0002}, {"LEFT", 0x0004}, {"RIGHT", 0x0008},
      {"START", 0x0010}, {"BACK", 0x0020}, {"LS", 0x0040},   {"RS", 0x0080},
      {"LB", 0x0100},    {"RB", 0x0200},   {"GUIDE", 0x0400}, {"A", 0x1000},
      {"B", 0x2000},     {"X", 0x4000},    {"Y", 0x8000},
  };
  for (const auto& e : kButtons) {
    if (e.name == name) return e.bit;
  }
  return 0;
}

inline bool ParseNumber(const std::string& s, double& out) {
  const char* b = s.data();
  const char* e = b + s.size();
  auto r = std::from_chars(b, e, out);
  return r.ec == std::errc() && r.ptr == e && std::isfinite(out);  // nan/inf não são tempos
}

inline bool ParseInt(const std::string& s, std::int32_t& out) {
  const char* b = s.data();
  const char* e = b + s.size();
  auto r = std::from_chars(b, e, out);
  return r.ec == std::errc() && r.ptr == e;
}

inline ParseResult Parse(std::string_view text) {
  ParseResult result;
  std::istringstream in{std::string(text)};
  std::string raw;
  int line_no = 0;
  double previous_start = 0.0;
  auto fail = [&](std::string why) {
    result.error = std::format("linha {}: {}", line_no, why);
    result.events.clear();
    return result;
  };
  while (std::getline(in, raw)) {
    ++line_no;
    std::string line = raw.substr(0, raw.find('#'));
    std::istringstream words(line);
    std::vector<std::string> w;
    for (std::string t; words >> t;) w.push_back(t);
    if (w.empty()) continue;
    if (w.size() == 1 && w[0] == "mission") {
      if (result.opening || result.events.empty()) return fail("mission: uma vez, depois da abertura");
      result.opening = result.events.size();
      previous_start = 0.0;
      continue;
    }
    if (w.size() < 3) return fail("esperado: <início> <duração> <ação> ...");
    Event ev;
    ev.line = line_no;
    bool relative = !w[0].empty() && w[0][0] == '+';
    if (!ParseNumber(relative ? w[0].substr(1) : w[0], ev.start) || ev.start < 0)
      return fail("início inválido: " + w[0]);
    if (relative) ev.start += previous_start;
    if (!ParseNumber(w[1], ev.duration) || ev.duration <= 0)
      return fail("duração inválida: " + w[1]);
    if (!std::isfinite(ev.start + ev.duration)) return fail("tempo fora do limite");
    std::string action = w[2];
    for (auto& c : action) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
    if (action == "press") {
      if (w.size() != 4) return fail("press <BOTÃO>[+BOTÃO...]");
      std::string names = w[3];
      size_t pos = 0;
      while (pos <= names.size()) {
        size_t plus = names.find('+', pos);
        std::string name = names.substr(pos, plus == std::string::npos ? std::string::npos : plus - pos);
        for (auto& c : name) c = static_cast<char>(std::toupper(static_cast<unsigned char>(c)));
        std::uint16_t bit = ButtonBit(name);
        if (!bit) return fail("botão desconhecido: " + name);
        ev.buttons |= bit;
        if (plus == std::string::npos) break;
        pos = plus + 1;
      }
    } else if (action == "stick") {
      if (w.size() != 6 || (w[3] != "L" && w[3] != "R")) return fail("stick <L|R> <x> <y>");
      ev.axis = w[3] == "L" ? 0 : 1;
      if (!ParseInt(w[4], ev.x) || !ParseInt(w[5], ev.y) || ev.x < -32768 || ev.x > 32767 ||
          ev.y < -32768 || ev.y > 32767)
        return fail("eixo fora de -32768..32767");
    } else if (action == "trigger") {
      if (w.size() != 5 || (w[3] != "L" && w[3] != "R")) return fail("trigger <L|R> <0..255>");
      ev.axis = w[3] == "L" ? 2 : 3;
      if (!ParseInt(w[4], ev.x) || ev.x < 0 || ev.x > 255) return fail("gatilho fora de 0..255");
    } else {
      return fail("ação desconhecida: " + w[2]);
    }
    previous_start = ev.start;
    std::string t = line;
    while (!t.empty() && std::isspace(static_cast<unsigned char>(t.back()))) t.pop_back();
    ev.text = t;
    result.events.push_back(std::move(ev));
  }
  return result;
}

/** Instante t dentro da abertura, que recomeça kOpeningPause s depois do fim do último evento. */
inline double OpeningTime(const std::vector<Event>& opening, double t) {
  constexpr double kOpeningPause = 4.0;
  if (opening.empty()) return t;
  double first = opening.front().start, end = 0.0;
  for (const auto& ev : opening) {
    first = std::min(first, ev.start);
    end = std::max(end, ev.start + ev.duration);
  }
  return t < first ? t : first + std::fmod(t - first, end + kOpeningPause - first);
}

/** Estado do controle virtual no instante t (segundos). Intervalo ativo: [início, início+duração). */
inline rex::hid::PadState StateAt(const std::vector<Event>& events, double t) {
  rex::hid::PadState s;
  for (const auto& ev : events) {
    if (t < ev.start || t >= ev.start + ev.duration) continue;
    s.buttons |= ev.buttons;
    switch (ev.axis) {
      case 0: s.thumb_lx = static_cast<std::int16_t>(ev.x); s.thumb_ly = static_cast<std::int16_t>(ev.y); break;
      case 1: s.thumb_rx = static_cast<std::int16_t>(ev.x); s.thumb_ry = static_cast<std::int16_t>(ev.y); break;
      case 2: s.left_trigger = static_cast<std::uint8_t>(ev.x); break;
      case 3: s.right_trigger = static_cast<std::uint8_t>(ev.x); break;
      default: break;
    }
  }
  return s;
}

}  // namespace genrex::script
