// Rex-Recomp — autor: Jhowzxcv (https://github.com/Jhowzxcv)
// Testes do modelo da tela de configurações (launcher/launcher_config.h).
#include "../../launcher/launcher_config.h"

#include <cstdio>
#include <string>

namespace {

int g_failures = 0;

void Check(bool ok, const char* what) {
  if (!ok) {
    std::printf("FALHA: %s\n", what);
    ++g_failures;
  }
}

using namespace rexlauncher;

const char* kPackaged =
    "# genrex - configuracao padrao\n"
    "[title]\n"
    "game_root = \"C:\\\\jogo\\\\assets\"\n"
    "\n"
    "[ui]\n"
    "fullscreen = true\n"
    "\n"
    "[hid]\n"
    "drivers = \"sdl3,xinput\"  # controles\n"
    "mnk_mode = true\n";

void TestPreservesUnmanagedKeys() {
  TomlDoc doc;
  doc.Parse(kPackaged);
  Options o = ReadOptions(doc);
  Check(o.display == 0, "tela cheia lida");
  Check(o.keyboard, "mnk_mode lido");
  o.display = 2;
  o.window_size = 2;
  o.render_scale = 2;
  o.frame_rate = kRateMonitor;
  o.show_fps = true;
  o.language = 4;
  o.volume = 150;
  o.antialias = 1;
  o.scene_samples = 2;
  WriteOptions(o, doc, 180.002);
  const std::string text = doc.Serialize();
  Check(text.find("game_root = \"C:\\\\jogo\\\\assets\"") != std::string::npos, "game_root intacto");
  Check(text.find("drivers = \"sdl3,xinput\"") != std::string::npos, "hid.drivers intacto");
  Check(text.find("# genrex - configuracao padrao") != std::string::npos, "comentário intacto");
  Check(text.find("fullscreen = false") != std::string::npos, "fullscreen trocado na linha existente");
  Check(text.find("[gpu.xenos]\nresolution_scale_three_quarters = false\nscene_msaa_samples = 2\n"
                  "swap_post_effect = \"fxaa\"") != std::string::npos,
        "tabela nova criada");
  Check(text.find("vblank_rate = 180.002") != std::string::npos, "taxa do monitor no vblank");
  Check(text.find("vsync = true") != std::string::npos, "taxa do monitor com VSync");
  Check(text.find("frame_limit = 0.0") != std::string::npos, "f64 com ponto decimal");
  Check(text.find("gain = 1.5") != std::string::npos, "volume como ganho");

  // Ida e volta: o que foi gravado é o que se lê.
  TomlDoc again;
  again.Parse(text);
  Check(ReadOptions(again) == o, "ler depois de gravar devolve as mesmas opções");
  // Gravar de novo não duplica chaves.
  WriteOptions(o, again, 180.002);
  const std::string twice = again.Serialize();
  size_t count = 0;
  for (size_t at = twice.find("show_fps"); at != std::string::npos; at = twice.find("show_fps", at + 1)) ++count;
  Check(count == 1, "show_fps uma vez só");
  Check(twice == text, "segunda gravação idêntica");
}

// 1,5x é a escala 2 com resolution_scale_three_quarters.
void TestOneAndHalfRenderScale() {
  TomlDoc doc;
  doc.Parse("[gpu]\nresolution_scale_x = 1\nresolution_scale_y = 1\n");
  Options o = ReadOptions(doc);
  o.render_scale = kRenderScaleOneAndHalf;
  WriteOptions(o, doc);
  const std::string text = doc.Serialize();
  Check(text.find("resolution_scale_x = 2\nresolution_scale_y = 2") != std::string::npos,
        "1,5x grava a escala 2");
  Check(text.find("resolution_scale_three_quarters = true") != std::string::npos,
        "1,5x liga os três quartos");
  Check(ReadOptions(doc).render_scale == kRenderScaleOneAndHalf, "1,5x lido de volta");
  for (const int scale : {1, 2, 3}) {
    o.render_scale = scale;
    WriteOptions(o, doc);
    Check(doc.Serialize().find("resolution_scale_three_quarters = false") != std::string::npos,
          "escala inteira desliga os três quartos");
    Check(ReadOptions(doc).render_scale == scale, "escala inteira lida de volta");
  }
  // Só vale para a escala 2: o runtime ignora nas outras.
  TomlDoc triple;
  triple.Parse("[gpu]\nresolution_scale_x = 3\n[gpu.xenos]\nresolution_scale_three_quarters = true\n");
  Check(ReadOptions(triple).render_scale == 3, "três quartos ignorado fora da escala 2");
}

void TestDefaultsAndDottedKeys() {
  TomlDoc empty;
  empty.Parse("");
  const Options d = ReadOptions(empty);
  Check(d.display == 0 && d.frame_rate == kRate60 && d.render_scale == 1 && d.scene_samples == 4,
        "padrões do runtime");
  Check(d.volume == 100 && d.language == 1 && d.anisotropic == 3, "padrões de áudio, idioma e filtro");

  TomlDoc dotted;
  dotted.Parse("gpu.vsync = false\n[gpu]\nvblank_rate = 30.0  # comentário\n");
  const Options o = ReadOptions(dotted);
  Check(o.frame_rate == kRateUnlimited, "chave com ponto no topo");
  TomlDoc thirty;
  thirty.Parse("[gpu]\nvsync = true\nvblank_rate = 30.0  # comentário\n");
  Check(ReadOptions(thirty).frame_rate == kRate30, "valor com comentário");
  Options low;
  low.frame_rate = kRateMonitor;
  TomlDoc sixty;
  WriteOptions(low, sixty, 60.0);
  Check(sixty.Serialize().find("vblank_rate = 0.0") != std::string::npos, "monitor de 60 Hz fica no padrão");
  dotted.SetRaw("gpu", "vsync", "true");
  Check(ParseBool(dotted.GetRaw("gpu", "vsync")).value_or(false), "troca a chave com ponto");
  Check(dotted.Serialize().find("gpu.vsync = true") != std::string::npos, "mantém a forma da chave");
}

void TestInvalidValuesFallBack() {
  TomlDoc doc;
  doc.Parse("[gpu]\nresolution_scale_x = 9\nanisotropic_override = 7\n"
            "[gpu.xenos]\nscene_msaa_samples = 3\n"
            "[kernel]\nuser_language = 2\n[apu]\ngain = 9.0\n");
  const Options o = ReadOptions(doc);
  Check(o.render_scale == 3, "escala limitada a 3");
  Check(o.anisotropic == 3, "filtro fora da lista vira 4x");
  Check(o.scene_samples == 4, "amostras fora da lista viram o original");
  Check(o.language == 1, "idioma sem áudio no jogo vira inglês");
  Check(o.volume == 200, "volume limitado a 200%");
}

void TestStrings() {
  Check(TomlString("a\"b\\c") == "\"a\\\"b\\\\c\"", "aspas e barras escapadas");
  Check(ParseString(std::string("\"C:\\\\x\"")).value_or("") == "C:\\x", "string lida");
  Check(TomlFloat(0.1) == "0.1" && TomlFloat(2.0) == "2.0", "float sem zeros sobrando");
  Check(StripComment("\"a # b\" # c") == "\"a # b\"", "# dentro de string não é comentário");
}

}  // namespace

int main() {
  TestPreservesUnmanagedKeys();
  TestOneAndHalfRenderScale();
  TestDefaultsAndDottedKeys();
  TestInvalidValuesFallBack();
  TestStrings();
  if (g_failures) {
    std::printf("%d falha(s)\n", g_failures);
    return 1;
  }
  std::printf("test_launcher_config: ok\n");
  return 0;
}
