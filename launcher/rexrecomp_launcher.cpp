// Rex-Recomp — autor: Jhowzxcv (https://github.com/Jhowzxcv)
// Tela de configurações antes do jogo (D-018). Lê e grava o genrex.toml ao lado
// do genrex.exe (launcher_config.h) e inicia o jogo com as pastas do pacote.
// Win32 + Direct3D 11 + Dear ImGui (cópia do SDK, licença MIT).

#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <d3d11.h>
#include <dwmapi.h>
#include <shellapi.h>

#include <algorithm>
#include <cstdio>
#include <filesystem>
#include <fstream>
#include <sstream>
#include <string>

#include "imgui.h"
#include "imgui_impl_dx11.h"
#include "imgui_impl_win32.h"
#include "launcher_config.h"

extern IMGUI_IMPL_API LRESULT ImGui_ImplWin32_WndProcHandler(HWND hwnd, UINT msg, WPARAM wparam,
                                                             LPARAM lparam);

namespace {

namespace fs = std::filesystem;
using namespace rexlauncher;

// ---------------------------------------------------------------------------
// Direct3D 11

ID3D11Device* g_device = nullptr;
ID3D11DeviceContext* g_context = nullptr;
IDXGISwapChain* g_swap_chain = nullptr;
ID3D11RenderTargetView* g_target = nullptr;
UINT g_resize_width = 0;
UINT g_resize_height = 0;

void CreateTarget() {
  ID3D11Texture2D* back = nullptr;
  if (SUCCEEDED(g_swap_chain->GetBuffer(0, IID_PPV_ARGS(&back)))) {
    g_device->CreateRenderTargetView(back, nullptr, &g_target);
    back->Release();
  }
}

void ReleaseTarget() {
  if (g_target) {
    g_target->Release();
    g_target = nullptr;
  }
}

bool CreateDevice(HWND hwnd) {
  DXGI_SWAP_CHAIN_DESC desc{};
  desc.BufferCount = 2;
  desc.BufferDesc.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
  desc.BufferUsage = DXGI_USAGE_RENDER_TARGET_OUTPUT;
  desc.OutputWindow = hwnd;
  desc.SampleDesc.Count = 1;
  desc.Windowed = TRUE;
  desc.SwapEffect = DXGI_SWAP_EFFECT_FLIP_DISCARD;
  const D3D_FEATURE_LEVEL levels[] = {D3D_FEATURE_LEVEL_11_0, D3D_FEATURE_LEVEL_10_0};
  D3D_FEATURE_LEVEL got{};
  HRESULT hr = D3D11CreateDeviceAndSwapChain(nullptr, D3D_DRIVER_TYPE_HARDWARE, nullptr, 0, levels,
                                             2, D3D11_SDK_VERSION, &desc, &g_swap_chain, &g_device,
                                             &got, &g_context);
  if (hr == DXGI_ERROR_UNSUPPORTED) {  // sem GPU utilizável: WARP
    hr = D3D11CreateDeviceAndSwapChain(nullptr, D3D_DRIVER_TYPE_WARP, nullptr, 0, levels, 2,
                                       D3D11_SDK_VERSION, &desc, &g_swap_chain, &g_device, &got,
                                       &g_context);
  }
  if (FAILED(hr)) {
    return false;
  }
  CreateTarget();
  return true;
}

void ReleaseDevice() {
  ReleaseTarget();
  if (g_swap_chain) g_swap_chain->Release();
  if (g_context) g_context->Release();
  if (g_device) g_device->Release();
  g_swap_chain = nullptr;
  g_context = nullptr;
  g_device = nullptr;
}

LRESULT WINAPI WndProc(HWND hwnd, UINT msg, WPARAM wparam, LPARAM lparam) {
  if (ImGui_ImplWin32_WndProcHandler(hwnd, msg, wparam, lparam)) {
    return 1;
  }
  switch (msg) {
    case WM_SIZE:
      if (wparam != SIZE_MINIMIZED) {
        g_resize_width = LOWORD(lparam);
        g_resize_height = HIWORD(lparam);
      }
      return 0;
    case WM_SYSCOMMAND:
      if ((wparam & 0xFFF0) == SC_KEYMENU) {  // Alt sozinho não abre o menu da janela
        return 0;
      }
      break;
    case WM_DESTROY:
      PostQuitMessage(0);
      return 0;
    default:
      break;
  }
  return DefWindowProcW(hwnd, msg, wparam, lparam);
}

// ---------------------------------------------------------------------------
// Arquivos e o jogo

struct Launcher {
  fs::path dir;     // pasta deste programa (o pacote dist/genrex)
  fs::path config;  // genrex.toml
  fs::path game;    // genrex.exe
  TomlDoc doc;
  Options options;
  Options saved;
  bool has_game = false;
  bool has_game_root = false;
  std::string status;
  bool status_error = false;
  bool quit = false;
  double monitor_hz = 60.0;  // frequência do monitor principal (DWM)
};

fs::path ExeDir() {
  wchar_t path[MAX_PATH] = {};
  const DWORD n = GetModuleFileNameW(nullptr, path, MAX_PATH);
  return fs::path(std::wstring(path, n)).parent_path();
}

void Load(Launcher& app) {
  app.dir = ExeDir();
  app.config = app.dir / "genrex.toml";
  app.game = app.dir / "genrex.exe";
  app.has_game = fs::exists(app.game);
  std::ifstream in(app.config, std::ios::binary);
  std::stringstream text;
  text << in.rdbuf();
  app.doc.Parse(text.str());
  app.options = ReadOptions(app.doc);
  app.saved = app.options;
  app.has_game_root = app.doc.GetRaw("title", "game_root").has_value();
  // Frequência real do monitor principal (ex.: 10000000/55555 = 180,002 Hz).
  DWM_TIMING_INFO timing{};
  timing.cbSize = sizeof(timing);
  if (SUCCEEDED(DwmGetCompositionTimingInfo(nullptr, &timing)) && timing.rateRefresh.uiDenominator) {
    app.monitor_hz = static_cast<double>(timing.rateRefresh.uiNumerator) /
                     static_cast<double>(timing.rateRefresh.uiDenominator);
  }
}

bool Save(Launcher& app) {
  WriteOptions(app.options, app.doc, app.monitor_hz);
  const fs::path temp = app.config.wstring() + L".tmp";
  {
    std::ofstream out(temp, std::ios::binary | std::ios::trunc);
    out << app.doc.Serialize();
    if (!out) {
      app.status = "Não foi possível gravar o genrex.toml.";
      app.status_error = true;
      return false;
    }
  }
  if (!MoveFileExW(temp.c_str(), app.config.c_str(), MOVEFILE_REPLACE_EXISTING)) {
    app.status = "Não foi possível substituir o genrex.toml.";
    app.status_error = true;
    return false;
  }
  app.saved = app.options;
  app.status = "Configurações salvas.";
  app.status_error = false;
  return true;
}

std::wstring Quoted(const fs::path& path) {
  return L"\"" + path.wstring() + L"\"";
}

bool Launch(Launcher& app) {
  // As mesmas pastas do atalho: saves, cache de shaders e logs dentro do pacote.
  std::wstring command = Quoted(app.game) + L" --app.user_root=" + Quoted(app.dir / "user") +
                         L" --app.cache_root=" + Quoted(app.dir / "cache") +
                         L" --app.log_root=" + Quoted(app.dir / "logs");
  STARTUPINFOW startup{};
  startup.cb = sizeof(startup);
  PROCESS_INFORMATION process{};
  if (!CreateProcessW(app.game.c_str(), command.data(), nullptr, nullptr, FALSE, 0, nullptr,
                      app.dir.c_str(), &startup, &process)) {
    app.status = "Não foi possível iniciar o genrex.exe.";
    app.status_error = true;
    return false;
  }
  CloseHandle(process.hThread);
  CloseHandle(process.hProcess);
  return true;
}

void OpenFolder(const fs::path& path) {
  std::error_code ec;
  fs::create_directories(path, ec);
  ShellExecuteW(nullptr, L"open", path.c_str(), nullptr, nullptr, SW_SHOWNORMAL);
}

// ---------------------------------------------------------------------------
// Interface

constexpr ImVec4 kAccent = ImVec4(0.95f, 0.55f, 0.16f, 1.0f);       // laranja
constexpr ImVec4 kAccentHover = ImVec4(1.00f, 0.64f, 0.27f, 1.0f);
constexpr ImVec4 kAccentActive = ImVec4(0.85f, 0.46f, 0.10f, 1.0f);

ImFont* g_bold = nullptr;

void ApplyTheme(float scale) {
  ImGuiStyle& style = ImGui::GetStyle();
  ImGui::StyleColorsDark(&style);
  style.WindowPadding = ImVec2(20, 16);
  style.FramePadding = ImVec2(10, 6);
  style.ItemSpacing = ImVec2(10, 7);
  style.CellPadding = ImVec2(6, 4);
  style.FrameRounding = 5;
  style.GrabRounding = 4;
  style.PopupRounding = 5;
  style.TabRounding = 5;
  style.ChildRounding = 6;
  style.ScaleAllSizes(scale);
  ImVec4* c = style.Colors;
  c[ImGuiCol_WindowBg] = ImVec4(0.09f, 0.10f, 0.11f, 1.0f);
  c[ImGuiCol_ChildBg] = ImVec4(0.12f, 0.13f, 0.14f, 1.0f);
  c[ImGuiCol_PopupBg] = ImVec4(0.13f, 0.14f, 0.15f, 1.0f);
  c[ImGuiCol_FrameBg] = ImVec4(0.18f, 0.19f, 0.21f, 1.0f);
  c[ImGuiCol_FrameBgHovered] = ImVec4(0.24f, 0.25f, 0.27f, 1.0f);
  c[ImGuiCol_FrameBgActive] = ImVec4(0.28f, 0.29f, 0.31f, 1.0f);
  c[ImGuiCol_Button] = ImVec4(0.20f, 0.21f, 0.23f, 1.0f);
  c[ImGuiCol_ButtonHovered] = ImVec4(0.27f, 0.28f, 0.30f, 1.0f);
  c[ImGuiCol_ButtonActive] = ImVec4(0.31f, 0.32f, 0.34f, 1.0f);
  c[ImGuiCol_Header] = ImVec4(0.95f, 0.55f, 0.16f, 0.35f);
  c[ImGuiCol_HeaderHovered] = ImVec4(0.95f, 0.55f, 0.16f, 0.55f);
  c[ImGuiCol_HeaderActive] = ImVec4(0.95f, 0.55f, 0.16f, 0.75f);
  c[ImGuiCol_CheckMark] = kAccent;
  c[ImGuiCol_SliderGrab] = kAccent;
  c[ImGuiCol_SliderGrabActive] = kAccentHover;
  c[ImGuiCol_Tab] = ImVec4(0.15f, 0.16f, 0.17f, 1.0f);
  c[ImGuiCol_TabHovered] = ImVec4(0.95f, 0.55f, 0.16f, 0.55f);
  c[ImGuiCol_TabSelected] = ImVec4(0.95f, 0.55f, 0.16f, 0.85f);
  c[ImGuiCol_TabSelectedOverline] = kAccent;
  c[ImGuiCol_Separator] = ImVec4(0.22f, 0.23f, 0.25f, 1.0f);
  c[ImGuiCol_NavCursor] = kAccentHover;
}

void LoadFonts(float scale) {
  ImGuiIO& io = ImGui::GetIO();
  wchar_t windows[MAX_PATH] = {};
  GetWindowsDirectoryW(windows, MAX_PATH);
  const fs::path fonts = fs::path(windows) / "Fonts";
  const float size = 18.0f * scale;
  const std::string regular = (fonts / "segoeui.ttf").string();
  const std::string bold = (fonts / "segoeuib.ttf").string();
  ImFont* base = fs::exists(regular) ? io.Fonts->AddFontFromFileTTF(regular.c_str(), size) : nullptr;
  if (!base) {
    ImFontConfig config;
    config.SizePixels = size;
    io.Fonts->AddFontDefault(&config);
  }
  g_bold = fs::exists(bold) ? io.Fonts->AddFontFromFileTTF(bold.c_str(), size) : nullptr;
}

template <size_t N>
bool ComboValue(const char* id, int& value, const std::array<Choice, N>& choices) {
  const int current = IndexOfValue(choices, value, 0);
  bool changed = false;
  if (ImGui::BeginCombo(id, choices[static_cast<size_t>(current)].label)) {
    for (size_t i = 0; i < N; ++i) {
      const bool selected = static_cast<int>(i) == current;
      if (ImGui::Selectable(choices[i].label, selected)) {
        value = choices[i].value;
        changed = true;
      }
      if (selected) ImGui::SetItemDefaultFocus();
    }
    ImGui::EndCombo();
  }
  return changed;
}

// Uma linha: rótulo (e ajuda em cinza) à esquerda, controle à direita.
void Row(const char* label, const char* help = nullptr) {
  ImGui::TableNextRow();
  ImGui::TableNextColumn();
  ImGui::AlignTextToFramePadding();
  ImGui::TextUnformatted(label);
  if (help) {
    ImGui::PushTextWrapPos(0.0f);
    ImGui::PushStyleColor(ImGuiCol_Text, ImGui::GetStyleColorVec4(ImGuiCol_TextDisabled));
    ImGui::TextUnformatted(help);
    ImGui::PopStyleColor();
    ImGui::PopTextWrapPos();
  }
  ImGui::TableNextColumn();
  ImGui::SetNextItemWidth(-FLT_MIN);
}

bool BeginRows(const char* id) {
  if (!ImGui::BeginTable(id, 2, ImGuiTableFlags_SizingStretchProp | ImGuiTableFlags_PadOuterX)) {
    return false;
  }
  ImGui::TableSetupColumn("rótulo", ImGuiTableColumnFlags_WidthStretch, 0.55f);
  ImGui::TableSetupColumn("controle", ImGuiTableColumnFlags_WidthStretch, 0.45f);
  return true;
}

void VideoTab(Options& o, double monitor_hz) {
  if (!BeginRows("##video")) return;
  Row("Modo de exibição");
  ComboValue("##display", o.display, kDisplayModes);

  Row("Tamanho da janela", "Usado no modo janela.");
  ImGui::BeginDisabled(o.display != 2);
  if (ImGui::BeginCombo("##window", kWindowSizes[static_cast<size_t>(o.window_size)].label)) {
    for (size_t i = 0; i < kWindowSizes.size(); ++i) {
      const bool selected = static_cast<int>(i) == o.window_size;
      if (ImGui::Selectable(kWindowSizes[i].label, selected)) o.window_size = static_cast<int>(i);
      if (selected) ImGui::SetItemDefaultFocus();
    }
    ImGui::EndCombo();
  }
  ImGui::EndDisabled();

  Row("Resolução interna",
      "Renderiza acima dos 720p originais: imagem mais nítida, mais carga na placa de vídeo.");
  ComboValue("##scale", o.render_scale, kRenderScales);

  Row("Suavização da cena (MSAA)",
      "Bordas dos objetos. Menos amostras rende mais FPS; com resolução interna acima de 1x a "
      "diferença quase não aparece.");
  ComboValue("##msaa", o.scene_samples, kSceneSamples);

  Row("Antisserrilhado", "Suaviza bordas serrilhadas (pós-processamento).");
  ComboValue("##aa", o.antialias, kAntialias);

  Row("Filtro de texturas", "Filtro anisotrópico: texturas nítidas em ângulos rasos.");
  ComboValue("##aniso", o.anisotropic, kAnisotropic);

  Row("Taxa de quadros",
      "60 é o ritmo original do console. \"Taxa do monitor\" sincroniza (VSync) com a "
      "frequência do seu monitor; \"Sem limite\" desliga o VSync e pode rasgar a imagem.");
  {
    char monitor_label[64];
    std::snprintf(monitor_label, sizeof(monitor_label), "Taxa do monitor (%.0f Hz)", monitor_hz);
    std::array<Choice, kFrameRates.size()> rates = kFrameRates;
    rates[1].label = monitor_label;
    ComboValue("##rate", o.frame_rate, rates);
  }

  Row("Mostrar FPS", "Contador no canto da tela. F5 liga e desliga durante o jogo.");
  ImGui::Checkbox("##fps", &o.show_fps);

  Row("Esconder o cursor do mouse", "Some depois de 2 segundos parado.");
  ImGui::Checkbox("##cursor", &o.hide_cursor);
  ImGui::EndTable();
}

void AudioTab(Options& o) {
  if (!BeginRows("##audio")) return;
  Row("Volume", "Acima de 100% amplifica o som do jogo.");
  ImGui::SliderInt("##volume", &o.volume, 0, 200, "%d%%", ImGuiSliderFlags_AlwaysClamp);
  Row("Silenciar em segundo plano", "Sem som enquanto a janela do jogo não está em foco.");
  ImGui::Checkbox("##mute", &o.mute_unfocused);
  ImGui::EndTable();
}

void ControlsTab(Options& o) {
  if (BeginRows("##controls")) {
    Row("Teclado e mouse como controle", "Para jogar sem controle (teclas abaixo).");
    ImGui::Checkbox("##keyboard", &o.keyboard);
    Row("Vibração");
    ImGui::Checkbox("##vibration", &o.vibration);
    Row("Zona morta dos analógicos", "Aumente se o personagem anda sozinho (drift).");
    ImGui::SliderInt("##deadzone", &o.deadzone, 0, 50, "%d%%", ImGuiSliderFlags_AlwaysClamp);
    Row("Controle em segundo plano", "O controle continua funcionando com a janela sem foco.");
    ImGui::Checkbox("##background", &o.background_input);
    ImGui::EndTable();
  }
  ImGui::Spacing();
  if (ImGui::CollapsingHeader("Teclas (teclado como controle)")) {
    if (ImGui::BeginTable("##keys", 2, ImGuiTableFlags_SizingStretchProp | ImGuiTableFlags_PadOuterX)) {
      static constexpr const char* kKeys[][2] = {
          {"Analógico esquerdo", "W A S D"},       {"Analógico direito", "Setas"},
          {"A (pular)", "Espaço  ou  ;"},          {"B (usar)", "Backspace  ou  '"},
          {"X (ataque leve)", "L"},                {"Y (ataque forte)", "P"},
          {"LB (bloquear / esquivar)", "1"},       {"RB", "3"},
          {"LT / RT", "Q  ou  I  /  E  ou  O"},    {"START (pausa)", "Enter  ou  X"},
          {"BACK (evoluções)", "Tab  ou  Z"},      {"Direcional", "Shift + setas"},
      };
      for (const auto& key : kKeys) {
        ImGui::TableNextRow();
        ImGui::TableNextColumn();
        ImGui::TextUnformatted(key[0]);
        ImGui::TableNextColumn();
        ImGui::TextDisabled("%s", key[1]);
      }
      ImGui::EndTable();
    }
  }
}

void GameTab(Launcher& app) {
  Options& o = app.options;
  if (BeginRows("##game")) {
    Row("Idioma", "Áudio e textos do jogo.");
    ComboValue("##language", o.language, kLanguages);
    ImGui::EndTable();
  }
  ImGui::Spacing();
  if (ImGui::Button("Abrir pasta de saves")) OpenFolder(app.dir / "user");
  ImGui::SameLine();
  if (ImGui::Button("Abrir pasta de logs")) OpenFolder(app.dir / "logs");
  ImGui::Spacing();
  ImGui::SeparatorText("Atalhos durante o jogo");
  ImGui::TextDisabled("F3 informações de depuração   F4 configurações do runtime");
  ImGui::TextDisabled("F5 contador de FPS   F7 conquistas   Alt+F4 sair");
}

bool AccentButton(const char* label, ImVec2 size) {
  ImGui::PushStyleColor(ImGuiCol_Button, kAccent);
  ImGui::PushStyleColor(ImGuiCol_ButtonHovered, kAccentHover);
  ImGui::PushStyleColor(ImGuiCol_ButtonActive, kAccentActive);
  ImGui::PushStyleColor(ImGuiCol_Text, ImVec4(0.08f, 0.06f, 0.04f, 1.0f));
  if (g_bold) ImGui::PushFont(g_bold, 0.0f);
  const bool pressed = ImGui::Button(label, size);
  if (g_bold) ImGui::PopFont();
  ImGui::PopStyleColor(4);
  return pressed;
}

void Play(Launcher& app) {
  if (Save(app) && Launch(app)) {
    app.quit = true;
  }
}

void Draw(Launcher& app) {
  const ImGuiViewport* viewport = ImGui::GetMainViewport();
  ImGui::SetNextWindowPos(viewport->WorkPos);
  ImGui::SetNextWindowSize(viewport->WorkSize);
  ImGui::Begin("##launcher", nullptr,
               ImGuiWindowFlags_NoDecoration | ImGuiWindowFlags_NoMove |
                   ImGuiWindowFlags_NoSavedSettings | ImGuiWindowFlags_NoBringToFrontOnFocus);

  const float base = ImGui::GetStyle().FontSizeBase;
  if (g_bold) ImGui::PushFont(g_bold, base * 1.9f);
  ImGui::TextColored(kAccent, "Rex-Recomp");
  if (g_bold) ImGui::PopFont();
  ImGui::TextDisabled("Generator Rex: Agent of Providence — port nativo para Windows");
  ImGui::Spacing();

  if (!app.has_game) {
    ImGui::TextColored(ImVec4(1.0f, 0.45f, 0.4f, 1.0f),
                       "genrex.exe não está nesta pasta: o botão Jogar fica desativado.");
  } else if (!app.has_game_root) {
    ImGui::TextColored(ImVec4(1.0f, 0.75f, 0.3f, 1.0f),
                       "genrex.toml sem title.game_root: o jogo não vai achar os arquivos.");
  }

  const ImGuiStyle& style = ImGui::GetStyle();
  const float button_height = ImGui::GetFrameHeight() * 1.35f;
  const float footer = button_height + style.ItemSpacing.y * 2 + style.WindowPadding.y * 0.5f;
  ImGui::BeginChild("##body", ImVec2(0, -footer), ImGuiChildFlags_None);
  if (ImGui::BeginTabBar("##tabs")) {
    if (ImGui::BeginTabItem("Vídeo")) {
      VideoTab(app.options, app.monitor_hz);
      ImGui::EndTabItem();
    }
    if (ImGui::BeginTabItem("Áudio")) {
      AudioTab(app.options);
      ImGui::EndTabItem();
    }
    if (ImGui::BeginTabItem("Controles")) {
      ControlsTab(app.options);
      ImGui::EndTabItem();
    }
    if (ImGui::BeginTabItem("Jogo")) {
      GameTab(app);
      ImGui::EndTabItem();
    }
    ImGui::EndTabBar();
  }
  ImGui::EndChild();
  ImGui::Separator();

  // Rodapé: restaurar à esquerda, estado no meio, salvar e jogar à direita,
  // todos na mesma altura (row_y).
  const float row_y = ImGui::GetCursorPosY();
  if (ImGui::Button("Restaurar padrões", ImVec2(0, button_height))) {
    app.options = Options{};
    app.status = "Padrões restaurados (ainda não salvos).";
    app.status_error = false;
  }
  const bool dirty = !(app.options == app.saved);
  const std::string state = dirty && !app.status_error ? "Alterações não salvas." : app.status;
  ImGui::SameLine();
  ImGui::SetCursorPosY(row_y + (button_height - ImGui::GetTextLineHeight()) / 2);
  ImGui::TextColored(app.status_error ? ImVec4(1.0f, 0.45f, 0.4f, 1.0f)
                                      : ImGui::GetStyleColorVec4(ImGuiCol_TextDisabled),
                     "%s", state.c_str());
  const float play_width = ImGui::CalcTextSize("JOGAR").x + style.FramePadding.x * 12;
  const float save_width = ImGui::CalcTextSize("Salvar").x + style.FramePadding.x * 4;
  ImGui::SameLine(ImGui::GetContentRegionMax().x - play_width - save_width - style.ItemSpacing.x);
  ImGui::SetCursorPosY(row_y);
  ImGui::BeginDisabled(!dirty);
  if (ImGui::Button("Salvar", ImVec2(save_width, button_height))) Save(app);
  ImGui::EndDisabled();
  ImGui::SameLine();
  ImGui::SetCursorPosY(row_y);
  ImGui::BeginDisabled(!app.has_game);
  if (AccentButton("JOGAR", ImVec2(play_width, button_height))) Play(app);
  ImGui::EndDisabled();

  // START do controle joga; Esc fecha (com nenhum menu aberto).
  if (app.has_game && ImGui::IsKeyPressed(ImGuiKey_GamepadStart, false)) Play(app);
  if (ImGui::IsKeyPressed(ImGuiKey_Escape, false) &&
      !ImGui::IsPopupOpen("", ImGuiPopupFlags_AnyPopupId)) {
    app.quit = true;
  }
  ImGui::End();
}

}  // namespace

int WINAPI wWinMain(HINSTANCE instance, HINSTANCE, PWSTR, int show) {
  ImGui_ImplWin32_EnableDpiAwareness();
  Launcher app;
  Load(app);

  const POINT origin{0, 0};
  const float scale = ImGui_ImplWin32_GetDpiScaleForMonitor(MonitorFromPoint(origin, MONITOR_DEFAULTTOPRIMARY));
  // icon.ico: o ícone do jogo que o package-dist gera da cópia do jogador.
  HICON icon_large = nullptr, icon_small = nullptr;
  const fs::path icon_file = app.dir / "icon.ico";
  if (fs::exists(icon_file)) {
    icon_large = static_cast<HICON>(LoadImageW(nullptr, icon_file.c_str(), IMAGE_ICON,
                                               GetSystemMetrics(SM_CXICON),
                                               GetSystemMetrics(SM_CYICON), LR_LOADFROMFILE));
    icon_small = static_cast<HICON>(LoadImageW(nullptr, icon_file.c_str(), IMAGE_ICON,
                                               GetSystemMetrics(SM_CXSMICON),
                                               GetSystemMetrics(SM_CYSMICON), LR_LOADFROMFILE));
  }
  if (!icon_large && app.has_game) ExtractIconExW(app.game.c_str(), 0, &icon_large, &icon_small, 1);

  WNDCLASSEXW wc{sizeof(wc), CS_CLASSDC, WndProc, 0, 0, instance, icon_large, nullptr, nullptr,
                 nullptr, L"RexRecompLauncher", icon_small};
  RegisterClassExW(&wc);
  RECT work{};
  SystemParametersInfoW(SPI_GETWORKAREA, 0, &work, 0);
  // Cabe a aba Vídeo inteira sem rolagem; nunca maior que a área de trabalho.
  const int width = std::min(static_cast<int>(860 * scale), static_cast<int>(work.right - work.left));
  const int height = std::min(static_cast<int>(900 * scale), static_cast<int>(work.bottom - work.top));
  HWND hwnd = CreateWindowExW(0, wc.lpszClassName, L"Rex-Recomp — Configurações",
                              WS_OVERLAPPEDWINDOW, work.left + (work.right - work.left - width) / 2,
                              work.top + (work.bottom - work.top - height) / 2, width, height,
                              nullptr, nullptr, instance, nullptr);
  const BOOL dark = TRUE;  // barra de título escura (Windows 10 2004+)
  DwmSetWindowAttribute(hwnd, 20 /* DWMWA_USE_IMMERSIVE_DARK_MODE */, &dark, sizeof(dark));

  if (!CreateDevice(hwnd)) {
    ReleaseDevice();
    MessageBoxW(nullptr, L"Não foi possível iniciar o Direct3D 11.", L"Rex-Recomp", MB_ICONERROR);
    return 1;
  }
  ShowWindow(hwnd, show == SW_SHOWMINNOACTIVE ? SW_SHOWNORMAL : show);
  UpdateWindow(hwnd);

  IMGUI_CHECKVERSION();
  ImGui::CreateContext();
  ImGuiIO& io = ImGui::GetIO();
  io.IniFilename = nullptr;  // nada de imgui.ini ao lado do jogo
  io.ConfigFlags |= ImGuiConfigFlags_NavEnableKeyboard | ImGuiConfigFlags_NavEnableGamepad;
  ApplyTheme(scale);
  LoadFonts(scale);
  ImGui_ImplWin32_Init(hwnd);
  ImGui_ImplDX11_Init(g_device, g_context);

  const float clear[4] = {0.09f, 0.10f, 0.11f, 1.0f};
  bool running = true;
  while (running && !app.quit) {
    MSG msg;
    while (PeekMessageW(&msg, nullptr, 0, 0, PM_REMOVE)) {
      TranslateMessage(&msg);
      DispatchMessageW(&msg);
      if (msg.message == WM_QUIT) running = false;
    }
    if (!running) break;
    if (g_resize_width && g_resize_height) {
      ReleaseTarget();
      g_swap_chain->ResizeBuffers(0, g_resize_width, g_resize_height, DXGI_FORMAT_UNKNOWN, 0);
      g_resize_width = g_resize_height = 0;
      CreateTarget();
    }
    ImGui_ImplDX11_NewFrame();
    ImGui_ImplWin32_NewFrame();
    ImGui::NewFrame();
    Draw(app);
    ImGui::Render();
    g_context->OMSetRenderTargets(1, &g_target, nullptr);
    g_context->ClearRenderTargetView(g_target, clear);
    ImGui_ImplDX11_RenderDrawData(ImGui::GetDrawData());
    g_swap_chain->Present(1, 0);
  }

  ImGui_ImplDX11_Shutdown();
  ImGui_ImplWin32_Shutdown();
  ImGui::DestroyContext();
  ReleaseDevice();
  DestroyWindow(hwnd);
  UnregisterClassW(wc.lpszClassName, wc.hInstance);
  if (icon_large) DestroyIcon(icon_large);
  if (icon_small) DestroyIcon(icon_small);
  return 0;
}
