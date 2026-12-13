// Generator Rex Recompiled — autor: Jhowzxcv (https://github.com/Jhowzxcv)
// genrex - ferramenta de memória para testes (ver genrex_memtool.h).
#include "genrex_memtool.h"

#include <algorithm>
#include <bit>
#include <charconv>
#include <cmath>
#include <fstream>
#include <cstring>
#include <format>
#include <mutex>
#include <sstream>
#include <string>
#include <vector>

#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>

#include <rex/kernel/guest_memory.h>
#include <rex/kernel/title_runtime.h>
#include <rex/logging/log_category.h>

namespace genrex::memtool {
namespace {

enum class Type { kF32, kU32, kU16, kU8 };

struct Candidate {
  rex::u32 address;
  rex::u32 raw;  // valor anterior, em ordem do host
};

struct Freeze {
  rex::u32 address;
  Type type;
  rex::u32 raw;
};

// Faixas onde o jogo guarda dados (docs do SDK, runtime/memory.md § Address Map):
// heaps virtuais (alocações do jogo), imagem (.data) e RAM física.
constexpr std::pair<rex::u32, rex::u32> kRanges[] = {
    {0x00010000u, 0x30000000u},
    {0x40000000u, 0x70000000u},
    {0x82000000u, 0x84000000u},
    {0xA0000000u, 0xC0000000u},
};
constexpr rex::u32 kChunk = 0x10000;   // 64 KiB: o maior tamanho de página dos heaps
constexpr size_t kMaxCandidates = 20'000'000;

std::mutex g_mutex;
std::vector<Candidate> g_candidates;
Type g_type = Type::kF32;
std::vector<Freeze> g_freezes;

// O "legível" do SDK é o estado do guest; a página do host pode estar protegida (vigiada,
// sem acesso). Ler direto faria o handler do SDK parar o jogo (crash de 13/12 em
// 0x44990000). Esta consulta olha a proteção real do host antes de cada acesso.
// Limitação aceita (ferramenta só de teste): entre a consulta e o acesso outra thread
// do jogo pode liberar/proteger a página — a janela é curta, mas não é zero.
bool HostAccessible(const void* p, size_t n, bool write) {
  auto* cur = static_cast<const std::byte*>(p);
  const auto* end = cur + n;
  while (cur < end) {
    MEMORY_BASIC_INFORMATION mbi{};
    if (VirtualQuery(cur, &mbi, sizeof(mbi)) == 0 || mbi.State != MEM_COMMIT) return false;
    const DWORD prot = mbi.Protect & 0xFF;
    if (mbi.Protect & (PAGE_GUARD | PAGE_NOACCESS)) return false;
    const bool readable = prot == PAGE_READONLY || prot == PAGE_READWRITE || prot == PAGE_WRITECOPY ||
                          prot == PAGE_EXECUTE_READ || prot == PAGE_EXECUTE_READWRITE ||
                          prot == PAGE_EXECUTE_WRITECOPY;
    const bool writable = prot == PAGE_READWRITE || prot == PAGE_EXECUTE_READWRITE;
    if (!(write ? writable : readable)) return false;
    cur = static_cast<const std::byte*>(mbi.BaseAddress) + mbi.RegionSize;
  }
  return true;
}

int Size(Type t) { return t == Type::kU8 ? 1 : t == Type::kU16 ? 2 : 4; }

bool ParseType(std::string_view s, Type& out) {
  if (s == "f32") out = Type::kF32;
  else if (s == "u32") out = Type::kU32;
  else if (s == "u16") out = Type::kU16;
  else if (s == "u8") out = Type::kU8;
  else return false;
  return true;
}

rex::u32 ReadRaw(const std::byte* p, Type t) {
  switch (t) {
    case Type::kU8: return static_cast<rex::u32>(p[0]);
    case Type::kU16: return (static_cast<rex::u32>(p[0]) << 8) | static_cast<rex::u32>(p[1]);
    default:
      return (static_cast<rex::u32>(p[0]) << 24) | (static_cast<rex::u32>(p[1]) << 16) |
             (static_cast<rex::u32>(p[2]) << 8) | static_cast<rex::u32>(p[3]);
  }
}

void WriteRaw(std::byte* p, Type t, rex::u32 v) {
  const int n = Size(t);
  for (int i = 0; i < n; ++i) p[i] = static_cast<std::byte>(v >> (8 * (n - 1 - i)));
}

double AsNumber(rex::u32 raw, Type t) {
  return t == Type::kF32 ? static_cast<double>(std::bit_cast<float>(raw)) : static_cast<double>(raw);
}

bool ParseValue(const std::string& s, Type t, rex::u32& raw) {
  if (t == Type::kF32) {
    float f = 0;
    auto r = std::from_chars(s.data(), s.data() + s.size(), f);
    if (r.ec != std::errc() || r.ptr != s.data() + s.size() || !std::isfinite(f)) return false;
    raw = std::bit_cast<rex::u32>(f);
    return true;
  }
  unsigned long long v = 0;
  int base = 10;
  std::string_view sv(s);
  if (sv.starts_with("0x")) { sv.remove_prefix(2); base = 16; }
  auto r = std::from_chars(sv.data(), sv.data() + sv.size(), v, base);
  const unsigned long long max = t == Type::kU8 ? 0xFFull : t == Type::kU16 ? 0xFFFFull : 0xFFFFFFFFull;
  if (r.ec != std::errc() || r.ptr != sv.data() + sv.size() || v > max) return false;
  raw = static_cast<rex::u32>(v);
  return true;
}

// Número decimal sem exceção (std::stod lançaria dentro do driver de entrada e
// derrubaria o jogo com uma entrada malformada).
bool ParseDouble(const std::string& s, double& out) {
  auto r = std::from_chars(s.data(), s.data() + s.size(), out);
  return r.ec == std::errc() && r.ptr == s.data() + s.size() && std::isfinite(out);
}

std::string Show(rex::u32 raw, Type t) {
  return t == Type::kF32 ? std::format("{:g}", std::bit_cast<float>(raw)) : std::format("{} (0x{:X})", raw, raw);
}

// Percorre a memória legível; f(endereço, ponteiro) para cada valor alinhado.
template <typename F>
void ForEachValue(rex::kernel::GuestMemory& mem, Type t, F&& f) {
  const rex::u32 step = static_cast<rex::u32>(Size(t));
  for (auto [begin, end] : kRanges) {
    for (rex::u64 a = begin; a < end; a += kChunk) {
      auto span = mem.GetReadOnlySpan(static_cast<rex::u32>(a), kChunk);
      if (!span) continue;
      const std::byte* p = span->data();
      // Por página de 4 KiB: um bloco parcialmente protegido no host não é descartado inteiro.
      for (rex::u32 page = 0; page < kChunk; page += 0x1000) {
        if (!HostAccessible(p + page, 0x1000, false)) continue;
        for (rex::u32 off = page; off + step <= page + 0x1000; off += step) {
          f(static_cast<rex::u32>(a) + off, p + off);
        }
      }
    }
  }
}

bool Matches(rex::u32 now, rex::u32 old, Type t, const std::string& cond, bool has_value, rex::u32 value,
             double lo, double hi) {
  const double n = AsNumber(now, t), o = AsNumber(old, t);
  if (t == Type::kF32 && !std::isfinite(n)) return false;
  if (cond == "eq") return has_value && (t == Type::kF32 ? std::fabs(n - AsNumber(value, t)) < 1e-3 : now == value);
  if (cond == "range") return n >= lo && n <= hi;
  if (cond == "changed") return now != old;
  if (cond == "unchanged") return now == old;
  if (cond == "decreased") return n < o;
  if (cond == "increased") return n > o;
  return false;
}

}  // namespace

void Command(std::string_view args) {
  auto* mem = REX_GUEST_MEMORY();
  if (!mem) {
    REXLOG_WARN("memtool: nenhum jogo carregado");
    return;
  }
  std::istringstream in{std::string(args)};
  std::string verb;
  in >> verb;
  std::lock_guard lock(g_mutex);

  // scan <tipo> <valor> | scan <tipo> range <min> <max> | snap <tipo>
  if (verb == "scan" || verb == "snap") {
    std::string type_name, a, b, c;
    in >> type_name >> a >> b >> c;
    Type t;
    if (!ParseType(type_name, t)) { REXLOG_WARN("memtool: tipo inválido '{}'", type_name); return; }
    std::string cond = verb == "snap" ? "all" : (a == "range" ? "range" : "eq");
    rex::u32 value = 0;
    double lo = 0, hi = 0;
    if (cond == "eq" && !ParseValue(a, t, value)) { REXLOG_WARN("memtool: valor inválido '{}'", a); return; }
    if (cond == "range" && (!ParseDouble(b, lo) || !ParseDouble(c, hi) || lo > hi)) {
      REXLOG_WARN("memtool: uso: scan <tipo> range <min> <max>");
      return;
    }
    g_candidates.clear();
    g_type = t;
    bool truncated = false;
    ForEachValue(*mem, t, [&](rex::u32 addr, const std::byte* p) {
      if (g_candidates.size() >= kMaxCandidates) { truncated = true; return; }
      const rex::u32 raw = ReadRaw(p, t);
      if (cond == "all" || Matches(raw, raw, t, cond, true, value, lo, hi)) g_candidates.push_back({addr, raw});
    });
    REXLOG_INFO("memtool: {} {} -> {} candidatos{}", verb, args, g_candidates.size(), truncated ? " (limite atingido)" : "");
    return;
  }

  // next <cond> [valor|min max] — cond: eq changed unchanged decreased increased range
  if (verb == "next") {
    std::string cond, a, b;
    in >> cond >> a >> b;
    if (cond.empty()) {
      REXLOG_WARN("memtool: uso: next <eq|changed|unchanged|decreased|increased|range> [valor]");
      return;
    }
    rex::u32 value = 0;
    double lo = 0, hi = 0;
    if (cond == "eq" && !ParseValue(a, g_type, value)) { REXLOG_WARN("memtool: valor inválido '{}'", a); return; }
    if (cond == "range" && (!ParseDouble(a, lo) || !ParseDouble(b, hi) || lo > hi)) {
      REXLOG_WARN("memtool: uso: next range <min> <max>");
      return;
    }
    // Candidatos estão em ordem de endereço: um span e uma consulta de proteção por
    // página de 4 KiB (antes era um por candidato — minutos com milhões deles).
    std::vector<Candidate> kept;
    rex::u32 chunk_base = 1;  // valor impossível (não alinhado)
    const std::byte* chunk = nullptr;
    for (const auto& cd : g_candidates) {
      const rex::u32 base = cd.address & ~0xFFFu;  // página de 4 KiB
      if (base != chunk_base) {
        chunk_base = base;
        chunk = nullptr;
        auto span = mem->GetReadOnlySpan(base, 0x1000);
        if (span && HostAccessible(span->data(), 0x1000, false)) chunk = span->data();
      }
      if (!chunk) continue;
      const rex::u32 now = ReadRaw(chunk + (cd.address - base), g_type);
      if (Matches(now, cd.raw, g_type, cond, true, value, lo, hi)) kept.push_back({cd.address, now});
    }
    g_candidates = std::move(kept);
    REXLOG_INFO("memtool: next {} -> {} candidatos", args.size() > 5 ? args.substr(5) : std::string_view(), g_candidates.size());
    return;
  }

  if (verb == "list") {
    size_t n = 0;
    for (const auto& cd : g_candidates) {
      auto span = mem->GetReadOnlySpan(cd.address, static_cast<rex::u32>(Size(g_type)));
      if (!span || !HostAccessible(span->data(), span->size(), false)) continue;
      REXLOG_INFO("memtool:   {:08X} = {}", cd.address, Show(ReadRaw(span->data(), g_type), g_type));
      if (++n >= 40) break;
    }
    REXLOG_INFO("memtool: list ({} de {})", n, g_candidates.size());
    return;
  }

  // read <endereço> <tipo> [quantidade] — valores consecutivos a partir do endereço
  if (verb == "read") {
    std::string addr_s, type_name, count_s;
    in >> addr_s >> type_name >> count_s;
    Type t;
    rex::u32 addr = 0, count = 1;
    if (!ParseValue(addr_s, Type::kU32, addr) || !ParseType(type_name, t) ||
        (!count_s.empty() && (!ParseValue(count_s, Type::kU32, count) || count == 0 || count > 256))) {
      REXLOG_WARN("memtool: uso: read <endereço> <f32|u32|u16|u8> [1..256]");
      return;
    }
    const rex::u32 size = static_cast<rex::u32>(Size(t));
    for (rex::u32 i = 0; i < count; ++i) {
      const rex::u32 a = addr + i * size;
      auto span = mem->GetReadOnlySpan(a, size);
      if (!span || !HostAccessible(span->data(), span->size(), false)) {
        REXLOG_INFO("memtool:   {:08X} = (inacessível)", a);
        continue;
      }
      REXLOG_INFO("memtool:   {:08X} = {}", a, Show(ReadRaw(span->data(), t), t));
    }
    return;
  }

  // dump <arquivo> — todos os candidatos (endereço,valor) num CSV
  if (verb == "dump") {
    std::string path;
    std::getline(in, path);
    const size_t first = path.find_first_not_of(' ');
    path = first == std::string::npos ? std::string() : path.substr(first);
    std::ofstream f;
    if (!path.empty()) f.open(path, std::ios::trunc);
    if (!f) {
      REXLOG_WARN("memtool: dump: não abre '{}'", path);
      return;
    }
    f << "address,value\n";
    size_t n = 0;
    for (const auto& cd : g_candidates) {
      auto span = mem->GetReadOnlySpan(cd.address, static_cast<rex::u32>(Size(g_type)));
      if (!span || !HostAccessible(span->data(), span->size(), false)) continue;
      f << std::format("{:08X},{}\n", cd.address, Show(ReadRaw(span->data(), g_type), g_type));
      ++n;
    }
    REXLOG_INFO("memtool: dump {} candidatos em {}", n, path);
    return;
  }

  // write|freeze <endereço> <tipo> <valor>
  if (verb == "write" || verb == "freeze") {
    std::string addr_s, type_name, value_s;
    in >> addr_s >> type_name >> value_s;
    Type t;
    rex::u32 addr = 0, raw = 0;
    if (!ParseValue(addr_s, Type::kU32, addr) || !ParseType(type_name, t) || !ParseValue(value_s, t, raw)) {
      REXLOG_WARN("memtool: uso: {} <endereço> <f32|u32|u16|u8> <valor>", verb);
      return;
    }
    auto span = mem->GetWritableSpan(addr, static_cast<rex::u32>(Size(t)));
    if (!span || !HostAccessible(span->data(), span->size(), true)) {
      REXLOG_WARN("memtool: {:08X} não é gravável", addr);
      return;
    }
    WriteRaw(span->data(), t, raw);
    if (verb == "freeze") {
      std::erase_if(g_freezes, [&](const Freeze& f) { return f.address == addr; });
      g_freezes.push_back({addr, t, raw});
    }
    REXLOG_INFO("memtool: {} {:08X} = {}", verb, addr, Show(raw, t));
    return;
  }

  if (verb == "unfreeze") {
    std::string addr_s;
    in >> addr_s;
    rex::u32 addr = 0;
    if (addr_s.empty()) g_freezes.clear();
    else if (ParseValue(addr_s, Type::kU32, addr)) std::erase_if(g_freezes, [&](const Freeze& f) { return f.address == addr; });
    REXLOG_INFO("memtool: unfreeze -> {} congelados", g_freezes.size());
    return;
  }

  REXLOG_WARN("memtool: comando desconhecido '{}' (scan snap next list read dump write freeze unfreeze)", verb);
}

void ApplyFreezes() {
  std::unique_lock lock(g_mutex, std::try_to_lock);
  if (!lock || g_freezes.empty()) return;
  auto* mem = REX_GUEST_MEMORY();
  if (!mem) return;
  for (const auto& f : g_freezes) {
    auto span = mem->GetWritableSpan(f.address, static_cast<rex::u32>(Size(f.type)));
    if (span && HostAccessible(span->data(), span->size(), true)) WriteRaw(span->data(), f.type, f.raw);
  }
}

}  // namespace genrex::memtool
