// Rex-Recomp — autor: Jhowzxcv (https://github.com/Jhowzxcv)
// Modelo da tela de configurações (D-018): lê e grava as opções no genrex.toml
// sem mexer no resto do arquivo (title.game_root, hid.drivers, comentários).
// Só cabeçalho e sem dependências do Windows: testado em tests/cpp.
#pragma once

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <optional>
#include <string>
#include <string_view>
#include <vector>

namespace rexlauncher {

// ---------------------------------------------------------------------------
// Editor de TOML por linhas: entende [tabela], chave = valor, chaves com ponto
// e comentários; altera só as linhas das chaves gravadas.

inline std::string_view Trim(std::string_view s) {
  const auto first = s.find_first_not_of(" \t\r");
  if (first == std::string_view::npos) {
    return {};
  }
  const auto last = s.find_last_not_of(" \t\r");
  return s.substr(first, last - first + 1);
}

// O valor de uma linha "chave = valor  # comentário", sem o comentário.
inline std::string_view StripComment(std::string_view value) {
  value = Trim(value);
  if (!value.empty() && (value[0] == '"' || value[0] == '\'')) {
    const char quote = value[0];
    for (size_t i = 1; i < value.size(); ++i) {
      if (quote == '"' && value[i] == '\\') {
        ++i;
      } else if (value[i] == quote) {
        return value.substr(0, i + 1);
      }
    }
    return value;
  }
  return Trim(value.substr(0, value.find('#')));
}

class TomlDoc {
 public:
  void Parse(std::string_view text) {
    lines_.clear();
    size_t start = 0;
    while (start <= text.size()) {
      const size_t end = text.find('\n', start);
      if (end == std::string_view::npos) {
        if (start < text.size()) {
          lines_.emplace_back(text.substr(start));
        }
        break;
      }
      lines_.emplace_back(text.substr(start, end - start));
      start = end + 1;
    }
    for (auto& line : lines_) {
      if (!line.empty() && line.back() == '\r') {
        line.pop_back();
      }
    }
  }

  std::string Serialize() const {
    std::string out;
    for (const auto& line : lines_) {
      out += line;
      out += '\n';
    }
    return out;
  }

  // Valor bruto (texto TOML) de "tabela.chave", onde quer que esteja escrito.
  std::optional<std::string> GetRaw(std::string_view table, std::string_view key) const {
    const std::string full = Join(table, key);
    std::string current;
    for (const auto& line : lines_) {
      std::string header;
      if (ParseHeader(line, header)) {
        current = header;
        continue;
      }
      std::string_view k, v;
      if (ParseKeyValue(line, k, v) && Join(current, k) == full) {
        return std::string(StripComment(v));
      }
    }
    return std::nullopt;
  }

  // Grava "tabela.chave = raw": troca a linha existente ou acrescenta na tabela
  // (criada no fim do arquivo quando não existe).
  void SetRaw(std::string_view table, std::string_view key, const std::string& raw) {
    const std::string full = Join(table, key);
    std::string current;
    bool replaced = false;
    for (size_t i = 0; i < lines_.size(); ++i) {
      std::string header;
      if (ParseHeader(lines_[i], header)) {
        current = header;
        continue;
      }
      std::string_view k, v;
      if (ParseKeyValue(lines_[i], k, v) && Join(current, k) == full) {
        if (replaced) {  // chave repetida: o TOML não aceita, fica só a primeira
          lines_.erase(lines_.begin() + static_cast<std::ptrdiff_t>(i));
          --i;
          continue;
        }
        const size_t indent = lines_[i].find_first_not_of(" \t");
        lines_[i] = lines_[i].substr(0, indent) + std::string(k) + " = " + raw;
        replaced = true;
      }
    }
    if (replaced) {
      return;
    }
    // Fim da seção da tabela: depois da última linha não vazia antes do próximo cabeçalho.
    current.clear();
    std::optional<size_t> insert_at;
    for (size_t i = 0; i < lines_.size(); ++i) {
      std::string header;
      if (ParseHeader(lines_[i], header)) {
        current = header;
        if (current == table) {
          insert_at = i + 1;
        }
        continue;
      }
      if (current == table && insert_at && !Trim(lines_[i]).empty()) {
        insert_at = i + 1;
      }
    }
    const std::string line = std::string(key) + " = " + raw;
    if (insert_at) {
      lines_.insert(lines_.begin() + static_cast<std::ptrdiff_t>(*insert_at), line);
      return;
    }
    if (table.empty()) {
      lines_.insert(lines_.begin(), line);
      return;
    }
    if (!lines_.empty() && !Trim(lines_.back()).empty()) {
      lines_.emplace_back();
    }
    lines_.push_back("[" + std::string(table) + "]");
    lines_.push_back(line);
  }

 private:
  static std::string Join(std::string_view table, std::string_view key) {
    return table.empty() ? std::string(key) : std::string(table) + "." + std::string(key);
  }

  static bool ParseHeader(std::string_view line, std::string& name) {
    line = StripComment(line);
    if (line.size() < 3 || line.front() != '[' || line[1] == '[' || line.back() != ']') {
      return false;
    }
    name = std::string(Trim(line.substr(1, line.size() - 2)));
    return true;
  }

  static bool ParseKeyValue(std::string_view line, std::string_view& key, std::string_view& value) {
    const std::string_view t = Trim(line);
    if (t.empty() || t[0] == '#' || t[0] == '[') {
      return false;
    }
    const size_t eq = t.find('=');
    if (eq == std::string_view::npos) {
      return false;
    }
    key = Trim(t.substr(0, eq));
    value = t.substr(eq + 1);
    return !key.empty() && key.find_first_of("\"' ") == std::string_view::npos;
  }

  std::vector<std::string> lines_;
};

// ---------------------------------------------------------------------------
// Valores TOML.

inline std::optional<bool> ParseBool(const std::optional<std::string>& raw) {
  if (raw && *raw == "true") return true;
  if (raw && *raw == "false") return false;
  return std::nullopt;
}

inline std::optional<double> ParseNumber(const std::optional<std::string>& raw) {
  if (!raw || raw->empty()) return std::nullopt;
  std::string text;
  for (char c : *raw) {
    if (c != '_') text += c;
  }
  char* end = nullptr;
  const double v = std::strtod(text.c_str(), &end);
  if (end != text.c_str() + text.size() || !std::isfinite(v)) return std::nullopt;
  return v;
}

inline std::optional<std::string> ParseString(const std::optional<std::string>& raw) {
  if (!raw || raw->size() < 2) return std::nullopt;
  const char q = raw->front();
  if ((q != '"' && q != '\'') || raw->back() != q) return std::nullopt;
  std::string out;
  for (size_t i = 1; i + 1 < raw->size(); ++i) {
    char c = (*raw)[i];
    if (q == '"' && c == '\\' && i + 2 < raw->size()) {
      c = (*raw)[++i];
      c = c == 'n' ? '\n' : c == 't' ? '\t' : c;
    }
    out += c;
  }
  return out;
}

inline std::string TomlBool(bool v) { return v ? "true" : "false"; }

inline std::string TomlInt(long long v) { return std::to_string(v); }

// Sempre com ponto decimal: os settings f64 do runtime esperam número de ponto flutuante.
inline std::string TomlFloat(double v) {
  char buf[32];
  std::snprintf(buf, sizeof(buf), "%.3f", v);
  std::string s = buf;
  while (s.size() > 1 && s.back() == '0' && s[s.size() - 2] != '.') s.pop_back();
  return s;
}

inline std::string TomlString(std::string_view v) {
  std::string out = "\"";
  for (char c : v) {
    if (c == '"' || c == '\\') out += '\\';
    out += c;
  }
  return out + "\"";
}

// ---------------------------------------------------------------------------
// Opções da tela.

struct Choice {
  int value;
  const char* label;
};

struct WindowSize {
  int width, height;
  const char* label;
};

inline constexpr std::array<WindowSize, 5> kWindowSizes = {{
    {1280, 720, "1280 x 720"},
    {1600, 900, "1600 x 900"},
    {1920, 1080, "1920 x 1080"},
    {2560, 1440, "2560 x 1440"},
    {3840, 2160, "3840 x 2160"},
}};

inline constexpr std::array<Choice, 3> kDisplayModes = {{
    {0, "Tela cheia (sem bordas)"},
    {1, "Tela cheia exclusiva"},
    {2, "Janela"},
}};

// 1,5x é a escala 2 com 3 de cada 4 pixels desenhados por eixo
// (gpu.xenos.resolution_scale_three_quarters, D-035).
inline constexpr int kRenderScaleOneAndHalf = 15;
inline constexpr std::array<Choice, 4> kRenderScales = {{
    {1, "1x  (1280 x 720, original)"},
    {kRenderScaleOneAndHalf, "1,5x  (1920 x 1080)"},
    {2, "2x  (2560 x 1440)"},
    {3, "3x  (3840 x 2160)"},
}};

// Amostras por pixel da cena 3D (gpu.xenos.scene_msaa_samples, D-033).
inline constexpr std::array<Choice, 3> kSceneSamples = {{
    {4, "4x  (original)"},
    {2, "2x"},
    {1, "Desligado (mais FPS)"},
}};

// Taxa de quadros. O jogo desenha um quadro por vblank do console; com VSync o
// runtime gera o vblank a gpu.vblank_rate (0 = 60 Hz do modo de vídeo), sem VSync
// o mais rápido possível. gpu.frame_limit só limita a tela, não o jogo (T-025).
enum FrameRate : int { kRate60 = 0, kRateMonitor = 1, kRate30 = 2, kRateUnlimited = 3 };
inline constexpr std::array<Choice, 4> kFrameRates = {{
    {kRate60, "60 FPS (original)"},
    {kRateMonitor, "Taxa do monitor"},
    {kRate30, "30 FPS"},
    {kRateUnlimited, "Sem limite (VSync desligado)"},
}};

inline constexpr std::array<Choice, 6> kAnisotropic = {{
    {-1, "Definido pelo jogo"},
    {0, "Desligado"},
    {2, "2x"},
    {3, "4x"},
    {4, "8x"},
    {5, "16x"},
}};

inline constexpr std::array<const char*, 3> kAntialiasValues = {"none", "fxaa", "fxaa_extreme"};
inline constexpr std::array<Choice, 3> kAntialias = {{
    {0, "Desligado"},
    {1, "FXAA"},
    {2, "FXAA forte"},
}};

// Idiomas com áudio no jogo (Sound/<idioma>), como IDs XLanguage.
inline constexpr std::array<Choice, 5> kLanguages = {{
    {1, "English"},
    {4, "Français"},
    {3, "Deutsch"},
    {6, "Italiano"},
    {5, "Español"},
}};

struct Options {
  int display = 0;           // índice em kDisplayModes
  int window_size = 0;       // índice em kWindowSizes
  int render_scale = 1;      // valor de kRenderScales
  int scene_samples = 4;     // valor de kSceneSamples
  int frame_rate = kRate60;  // valor de kFrameRates
  bool show_fps = false;
  int anisotropic = 3;       // valor de kAnisotropic
  int antialias = 0;         // índice em kAntialias
  bool hide_cursor = true;
  int volume = 100;          // % (apu.gain x 100), 0 a 200
  bool mute_unfocused = false;
  bool keyboard = true;      // teclado e mouse como controle
  bool vibration = true;
  int deadzone = 0;          // % do curso do analógico, 0 a 50
  bool background_input = false;
  int language = 1;          // valor de kLanguages

  bool operator==(const Options&) const = default;
};

template <size_t N>
int IndexOfValue(const std::array<Choice, N>& choices, int value, int fallback) {
  for (size_t i = 0; i < N; ++i) {
    if (choices[i].value == value) return static_cast<int>(i);
  }
  return fallback;
}

inline Options ReadOptions(const TomlDoc& doc) {
  Options o;
  const bool fullscreen = ParseBool(doc.GetRaw("ui", "fullscreen")).value_or(true);
  const bool exclusive = ParseBool(doc.GetRaw("ui", "fullscreen_exclusive")).value_or(false);
  o.display = !fullscreen ? 2 : exclusive ? 1 : 0;
  const int w = static_cast<int>(ParseNumber(doc.GetRaw("ui", "window_width")).value_or(0));
  const int h = static_cast<int>(ParseNumber(doc.GetRaw("ui", "window_height")).value_or(0));
  for (size_t i = 0; i < kWindowSizes.size(); ++i) {
    if (kWindowSizes[i].width == w && kWindowSizes[i].height == h) o.window_size = static_cast<int>(i);
  }
  o.hide_cursor = ParseNumber(doc.GetRaw("ui", "cursor_timeout")).value_or(0.0) > 0.0;

  const int scale = static_cast<int>(ParseNumber(doc.GetRaw("gpu", "resolution_scale_x")).value_or(1));
  o.render_scale = std::clamp(scale, 1, 3);
  if (o.render_scale == 2 &&
      ParseBool(doc.GetRaw("gpu.xenos", "resolution_scale_three_quarters")).value_or(false)) {
    o.render_scale = kRenderScaleOneAndHalf;
  }
  const int samples =
      static_cast<int>(ParseNumber(doc.GetRaw("gpu.xenos", "scene_msaa_samples")).value_or(4));
  o.scene_samples = IndexOfValue(kSceneSamples, samples, -1) >= 0 ? samples : 4;
  const bool vsync = ParseBool(doc.GetRaw("gpu", "vsync")).value_or(true);
  const double vblank = ParseNumber(doc.GetRaw("gpu", "vblank_rate")).value_or(0.0);
  if (!vsync) {
    o.frame_rate = kRateUnlimited;
  } else if (vblank > 0.0 && vblank < 45.0) {
    o.frame_rate = kRate30;
  } else if (vblank > 61.0) {
    o.frame_rate = kRateMonitor;
  } else {
    o.frame_rate = kRate60;
  }
  const int aniso = static_cast<int>(ParseNumber(doc.GetRaw("gpu", "anisotropic_override")).value_or(3));
  o.anisotropic = IndexOfValue(kAnisotropic, aniso, -1) >= 0 ? aniso : 3;
  const std::string post = ParseString(doc.GetRaw("gpu.xenos", "swap_post_effect")).value_or("none");
  for (size_t i = 0; i < kAntialiasValues.size(); ++i) {
    if (post == kAntialiasValues[i]) o.antialias = static_cast<int>(i);
  }
  o.show_fps = ParseBool(doc.GetRaw("genrex", "show_fps")).value_or(false);

  const double gain = ParseNumber(doc.GetRaw("apu", "gain")).value_or(1.0);
  o.volume = std::clamp(static_cast<int>(std::lround(gain * 100.0)), 0, 200);
  o.mute_unfocused = ParseBool(doc.GetRaw("apu", "mute_unfocused")).value_or(false);

  o.keyboard = ParseBool(doc.GetRaw("hid", "mnk_mode")).value_or(false);
  o.vibration = ParseBool(doc.GetRaw("hid", "vibration")).value_or(true);
  const double dz = ParseNumber(doc.GetRaw("hid", "left_stick_deadzone")).value_or(0.0);
  o.deadzone = std::clamp(static_cast<int>(std::lround(dz * 100.0)), 0, 50);
  o.background_input = ParseBool(doc.GetRaw("hid", "background_input")).value_or(false);

  const int lang = static_cast<int>(ParseNumber(doc.GetRaw("kernel", "user_language")).value_or(1));
  o.language = IndexOfValue(kLanguages, lang, -1) >= 0 ? lang : 1;
  return o;
}

// monitor_hz: frequência do monitor (DWM), usada por "Taxa do monitor".
inline void WriteOptions(const Options& o, TomlDoc& doc, double monitor_hz = 60.0) {
  doc.SetRaw("ui", "fullscreen", TomlBool(o.display != 2));
  doc.SetRaw("ui", "fullscreen_exclusive", TomlBool(o.display == 1));
  const WindowSize& size = kWindowSizes[static_cast<size_t>(std::clamp(o.window_size, 0, 4))];
  doc.SetRaw("ui", "window_width", TomlInt(size.width));
  doc.SetRaw("ui", "window_height", TomlInt(size.height));
  doc.SetRaw("ui", "cursor_timeout", TomlFloat(o.hide_cursor ? 2.0 : 0.0));

  double vblank = 0.0;  // 60 Hz do modo de vídeo
  if (o.frame_rate == kRate30) {
    vblank = 30.0;
  } else if (o.frame_rate == kRateMonitor && monitor_hz > 61.0) {
    vblank = std::min(monitor_hz, 1000.0);
  }
  doc.SetRaw("gpu", "vsync", TomlBool(o.frame_rate != kRateUnlimited));
  doc.SetRaw("gpu", "vblank_rate", TomlFloat(vblank));
  doc.SetRaw("gpu", "frame_limit", TomlFloat(0.0));
  const bool one_and_half = o.render_scale == kRenderScaleOneAndHalf;
  const int render_scale = one_and_half ? 2 : o.render_scale;
  doc.SetRaw("gpu", "resolution_scale_x", TomlInt(render_scale));
  doc.SetRaw("gpu", "resolution_scale_y", TomlInt(render_scale));
  doc.SetRaw("gpu.xenos", "resolution_scale_three_quarters", TomlBool(one_and_half));
  doc.SetRaw("gpu", "anisotropic_override", TomlInt(o.anisotropic));
  doc.SetRaw("gpu.xenos", "scene_msaa_samples", TomlInt(o.scene_samples));
  doc.SetRaw("gpu.xenos", "swap_post_effect",
             TomlString(kAntialiasValues[static_cast<size_t>(std::clamp(o.antialias, 0, 2))]));

  doc.SetRaw("apu", "gain", TomlFloat(o.volume / 100.0));
  doc.SetRaw("apu", "mute_unfocused", TomlBool(o.mute_unfocused));

  doc.SetRaw("hid", "mnk_mode", TomlBool(o.keyboard));
  doc.SetRaw("hid", "vibration", TomlBool(o.vibration));
  doc.SetRaw("hid", "left_stick_deadzone", TomlFloat(o.deadzone / 100.0));
  doc.SetRaw("hid", "right_stick_deadzone", TomlFloat(o.deadzone / 100.0));
  doc.SetRaw("hid", "background_input", TomlBool(o.background_input));

  doc.SetRaw("kernel", "user_language", TomlInt(o.language));
  doc.SetRaw("genrex", "show_fps", TomlBool(o.show_fps));
}

}  // namespace rexlauncher
