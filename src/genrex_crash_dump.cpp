// Rex-Recomp — autor: Jhowzxcv (https://github.com/Jhowzxcv)
// Dump automático no crash — ver genrex_crash_dump.h e D-017.
#include "genrex_crash_dump.h"

#include <algorithm>
#include <atomic>
#include <cwchar>
#include <filesystem>
#include <string>
#include <system_error>
#include <vector>

#include <rex/kernel/guest_memory.h>
#include <rex/kernel/memory_view.h>
#include <rex/kernel/title_runtime.h>
#include <rex/logging/log_category.h>
#include <rex/settings_registry.h>

#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <dbghelp.h>
#include <psapi.h>

namespace genrex {

namespace {

namespace fs = std::filesystem;

using MiniDumpWriteDumpFn = BOOL(WINAPI*)(HANDLE, DWORD, HANDLE, MINIDUMP_TYPE,
                                          PMINIDUMP_EXCEPTION_INFORMATION,
                                          PMINIDUMP_USER_STREAM_INFORMATION,
                                          PMINIDUMP_CALLBACK_INFORMATION);

constexpr size_t kKeepDumps = 3;  // os mais antigos saem na próxima inicialização
constexpr DWORD kWaitOtherDumpMs = 120000;

// Layout do runtime (kernel/memory.cpp): visão virtual do guest em membase e a
// RAM física (512 MiB) em membase + 4 GiB. As faixas 0xA0000000+ da visão
// virtual são apelidos da RAM física, então entram uma vez só, pela visão física.
constexpr ULONG64 kGuestDataEnd = 0xA0000000;
constexpr ULONG64 kPhysicalOffset = 0x100000000;
constexpr ULONG64 kPhysicalSize = 0x20000000;

// "game" (padrão): memória do guest + imagens do jogo/runtime + pilhas (~0,7 GB).
// "mini": sem a RAM física (~0,25 GB). "full": memória inteira do processo (~3,8 GB).
enum class DumpLevel { kGame, kMini, kFull };

struct Range {
  ULONG64 base;
  ULONG size;
};
constexpr size_t kMaxRanges = 16384;

MiniDumpWriteDumpFn g_write_dump = nullptr;
LPTOP_LEVEL_EXCEPTION_FILTER g_previous = nullptr;
wchar_t g_dir[MAX_PATH] = {};
DumpLevel g_level = DumpLevel::kGame;
ULONG64 g_guest_base = 0;
// Preenchidas no crash sem alocar: o heap pode estar travado por outra thread.
Range g_ranges[kMaxRanges];
size_t g_range_count = 0;
size_t g_range_next = 0;
std::atomic<int> g_state{0};  // 0 livre, 1 gravando, 2 gravado
std::atomic<bool> g_crash_test{false};

void AddRange(ULONG64 base, ULONG64 size) {
  constexpr ULONG64 kChunk = 0x10000000;
  while (size && g_range_count < kMaxRanges) {
    const auto chunk = static_cast<ULONG>(std::min(size, kChunk));
    g_ranges[g_range_count++] = {base, chunk};
    base += chunk;
    size -= chunk;
  }
}

// Acrescenta as partes confirmadas e legíveis de [start, end).
void AddCommitted(ULONG64 start, ULONG64 end) {
  for (ULONG64 at = start; at < end;) {
    MEMORY_BASIC_INFORMATION info{};
    if (!VirtualQuery(reinterpret_cast<const void*>(at), &info, sizeof(info))) {
      return;
    }
    const auto region = reinterpret_cast<ULONG64>(info.BaseAddress);
    const ULONG64 stop = std::min(region + info.RegionSize, end);
    if (stop <= at) {
      return;
    }
    if (info.State == MEM_COMMIT && info.Protect && !(info.Protect & (PAGE_NOACCESS | PAGE_GUARD))) {
      AddRange(at, stop - at);
    }
    at = stop;
  }
}

// genrex.exe e as DLLs do runtime (rex*.dll): o leitor precisa da tabela
// guest->host e do código antes de cada endereço de retorno.
void AddOwnModules() {
  HMODULE modules[1024];
  DWORD needed = 0;
  const HANDLE process = GetCurrentProcess();
  if (!EnumProcessModules(process, modules, sizeof(modules), &needed)) {
    return;
  }
  const HMODULE exe = GetModuleHandleW(nullptr);
  const DWORD count = std::min<DWORD>(needed / sizeof(HMODULE), 1024);
  for (DWORD i = 0; i < count; ++i) {
    wchar_t name[MAX_PATH] = {};
    if (!GetModuleBaseNameW(process, modules[i], name, MAX_PATH)) {
      continue;
    }
    if (modules[i] != exe && _wcsnicmp(name, L"rex", 3) != 0) {
      continue;
    }
    MODULEINFO info{};
    if (GetModuleInformation(process, modules[i], &info, sizeof(info))) {
      const auto base = reinterpret_cast<ULONG64>(info.lpBaseOfDll);
      AddCommitted(base, base + info.SizeOfImage);
    }
  }
}

void CollectRanges() {
  g_range_count = 0;
  g_range_next = 0;
  if (g_guest_base) {
    AddCommitted(g_guest_base, g_guest_base + kGuestDataEnd);
    if (g_level == DumpLevel::kGame) {
      const ULONG64 physical = g_guest_base + kPhysicalOffset;
      AddCommitted(physical, physical + kPhysicalSize);
    }
  }
  AddOwnModules();
}

BOOL CALLBACK DumpCallback(PVOID, PMINIDUMP_CALLBACK_INPUT input,
                           PMINIDUMP_CALLBACK_OUTPUT output) {
  if (input && output && input->CallbackType == MemoryCallback) {
    if (g_range_next >= g_range_count) {
      return FALSE;  // fim das faixas extras
    }
    output->MemoryBase = g_ranges[g_range_next].base;
    output->MemorySize = g_ranges[g_range_next].size;
    ++g_range_next;
  }
  return TRUE;
}

std::string SettingText(std::string_view name) {
  auto setting = REX_SETTINGS().Find(name);
  return setting ? (*setting)->GetText() : std::string();
}

fs::path Utf8Path(const std::string& text) {
  return fs::path(std::u8string(text.begin(), text.end()));
}

fs::path ExeDir() {
  wchar_t path[MAX_PATH] = {};
  const DWORD n = GetModuleFileNameW(nullptr, path, MAX_PATH);
  return n ? fs::path(std::wstring(path, n)).parent_path() : fs::current_path();
}

// app.log_root pode vir como "{app.root}/logs"; app.root vazio = pasta do exe.
fs::path ResolveLogRoot() {
  std::string text = SettingText("app.log_root");
  constexpr std::string_view kRoot = "{app.root}";
  if (const size_t at = text.find(kRoot); at != std::string::npos) {
    std::string root = SettingText("app.root");
    if (root.empty()) {
      const std::u8string exe = ExeDir().u8string();
      root.assign(exe.begin(), exe.end());
    }
    text.replace(at, kRoot.size(), root);
  }
  return text.empty() ? ExeDir() / "logs" : Utf8Path(text);
}

void PruneOldDumps(const fs::path& dir) {
  std::error_code ec;
  std::vector<fs::path> dumps;
  for (const auto& entry : fs::directory_iterator(dir, ec)) {
    const std::wstring name = entry.path().filename().wstring();
    if (entry.is_regular_file(ec) && name.starts_with(L"genrex_crash_") &&
        name.ends_with(L".dmp")) {
      dumps.push_back(entry.path());
    }
  }
  if (dumps.size() < kKeepDumps) {
    return;
  }
  std::sort(dumps.begin(), dumps.end());  // nome com data e hora: ordem cronológica
  for (size_t i = 0; i + (kKeepDumps - 1) < dumps.size(); ++i) {
    fs::remove(dumps[i], ec);
  }
}

void WriteDump(EXCEPTION_POINTERS* info) {
  SYSTEMTIME now{};
  GetLocalTime(&now);
  wchar_t path[MAX_PATH] = {};
  if (std::swprintf(path, MAX_PATH, L"%ls\\genrex_crash_%04u%02u%02u-%02u%02u%02u.dmp", g_dir,
                    now.wYear, now.wMonth, now.wDay, now.wHour, now.wMinute, now.wSecond) < 0) {
    return;
  }
  HANDLE file = CreateFileW(path, GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS,
                            FILE_ATTRIBUTE_NORMAL, nullptr);
  if (file == INVALID_HANDLE_VALUE) {
    return;
  }
  MINIDUMP_EXCEPTION_INFORMATION exception{};
  exception.ThreadId = GetCurrentThreadId();
  exception.ExceptionPointers = info;
  exception.ClientPointers = FALSE;
  // Pilhas de todas as threads e mapa de memória sempre; o resto conforme o nível.
  int type = MiniDumpWithFullMemoryInfo | MiniDumpWithHandleData | MiniDumpWithThreadInfo |
             MiniDumpWithUnloadedModules | MiniDumpWithIndirectlyReferencedMemory |
             MiniDumpIgnoreInaccessibleMemory;
  MINIDUMP_CALLBACK_INFORMATION callback{};
  MINIDUMP_CALLBACK_INFORMATION* callback_ptr = nullptr;
  if (g_level == DumpLevel::kFull) {
    type |= MiniDumpWithFullMemory;
  } else {
    CollectRanges();
    callback.CallbackRoutine = DumpCallback;
    callback_ptr = &callback;
  }
  g_write_dump(GetCurrentProcess(), GetCurrentProcessId(), file, static_cast<MINIDUMP_TYPE>(type),
               &exception, nullptr, callback_ptr);
  CloseHandle(file);
}

LONG WINAPI DumpFilter(EXCEPTION_POINTERS* info) {
  int expected = 0;
  if (g_state.compare_exchange_strong(expected, 1)) {
    WriteDump(info);
    g_state.store(2);
  } else {
    // Outra thread caiu junto: não deixa o processo terminar no meio da gravação.
    for (DWORD waited = 0; g_state.load() == 1 && waited < kWaitOtherDumpMs; waited += 50) {
      Sleep(50);
    }
  }
  return g_previous ? g_previous(info) : EXCEPTION_CONTINUE_SEARCH;
}

}  // namespace

void InstallCrashDump() {
  char env[16] = {};
  const DWORD env_len = GetEnvironmentVariableA("GENREX_CRASH_DUMP", env, sizeof(env));
  const std::string_view mode = env_len && env_len < sizeof(env) ? std::string_view(env, env_len)
                                                                 : std::string_view("game");
  if (mode == "0" || mode == "off") {
    REXSYS_INFO("Rex-Recomp: dump de crash desligado (GENREX_CRASH_DUMP={})", mode);
    return;
  }
  g_level = mode == "full" ? DumpLevel::kFull : mode == "mini" ? DumpLevel::kMini : DumpLevel::kGame;
  if (auto* memory = REX_GUEST_MEMORY()) {
    g_guest_base = reinterpret_cast<ULONG64>(memory->GetView().GetVirtualMembase());
  }
  // Só da pasta do sistema: uma dbghelp.dll ao lado do exe não é carregada.
  HMODULE dbghelp = LoadLibraryExW(L"dbghelp.dll", nullptr, LOAD_LIBRARY_SEARCH_SYSTEM32);
  if (dbghelp) {
    g_write_dump =
        reinterpret_cast<MiniDumpWriteDumpFn>(GetProcAddress(dbghelp, "MiniDumpWriteDump"));
  }
  if (!g_write_dump) {
    REXSYS_WARN("Rex-Recomp: dump de crash indisponível (dbghelp.dll sem MiniDumpWriteDump)");
    return;
  }
  const fs::path dir = ResolveLogRoot();
  std::error_code ec;
  fs::create_directories(dir, ec);
  const std::wstring wide = dir.wstring();
  if (wide.size() + 40 >= MAX_PATH) {
    REXSYS_WARN("Rex-Recomp: dump de crash desligado (caminho longo demais)");
    return;
  }
  wcsncpy_s(g_dir, wide.c_str(), _TRUNCATE);
  PruneOldDumps(dir);
  g_previous = SetUnhandledExceptionFilter(DumpFilter);
  const std::u8string shown = dir.u8string();
  REXSYS_INFO("Rex-Recomp: dump de crash ativo ({}) em {}",
              g_level == DumpLevel::kFull   ? "full"
              : g_level == DumpLevel::kMini ? "mini"
                                            : "game",
              std::string(shown.begin(), shown.end()));
}

void RequestCrashTest() {
  g_crash_test.store(true);
}

bool TakeCrashTestRequest() {
  return g_crash_test.load(std::memory_order_relaxed) && g_crash_test.exchange(false);
}

}  // namespace genrex
