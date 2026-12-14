# Rex-Recomp — Jhowzxcv
"""Lê um dump de crash do genrex (D-017) e mostra o que cada thread fazia.

Para cada thread: o endereço atual e os endereços de retorno achados na pilha
(só os precedidos de uma instrução call), traduzidos para a função recompilada
do jogo (sub_XXXXXXXX +deslocamento) ou para módulo+offset. A tabela
guest->host vem da imagem do genrex.exe gravada no próprio dump.

Uso:
  py -3.13 -I scripts/read_crash_dump.py <dump.dmp> [--all] [--frames N]
         [--guest ENDERECO[:BYTES] ...] [--guest-base 0x100000000]

  --all      mostra também threads sem nenhuma função do jogo na pilha
  --guest    hex da memória guest (endereço virtual do guest, ex. 0x4005E960:0x80)

O dump contém memória do jogo: não sai desta máquina (CLAUDE.md, regra 1).
"""
from __future__ import annotations

import argparse
import bisect
import mmap
import struct
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import symbolize_crash  # noqa: E402

THREAD_LIST, MODULE_LIST, MEMORY_LIST, EXCEPTION, MEMORY64_LIST, THREAD_NAMES = 3, 4, 5, 6, 9, 24
PHYSICAL_OFFSET = 0x100000000  # RAM física do guest: base virtual + 4 GiB (kernel/memory.cpp)
CTX_RSP, CTX_RIP = 0x98, 0xF8
DEFAULT_GUEST_BASE = 0x100000000
EXCEPTION_NAMES = {0xC0000005: "ACCESS_VIOLATION", 0xC00000FD: "STACK_OVERFLOW",
                   0xC0000409: "STACK_BUFFER_OVERRUN", 0xC0000374: "HEAP_CORRUPTION",
                   0x80000003: "BREAKPOINT", 0xC000001D: "ILLEGAL_INSTRUCTION",
                   0xE06D7363: "C++ EXCEPTION"}


class Dump:
    def __init__(self, path: Path):
        self.file = open(path, "rb")
        self.mm = mmap.mmap(self.file.fileno(), 0, access=mmap.ACCESS_READ)
        sig, _ver, count, dir_rva = struct.unpack_from("<4sIII", self.mm, 0)
        if sig != b"MDMP":
            self.close()
            raise ValueError("não é um minidump")
        self.streams = {}
        for i in range(count):
            kind, size, rva = struct.unpack_from("<III", self.mm, dir_rva + 12 * i)
            self.streams.setdefault(kind, (rva, size))
        self._index_memory()

    def close(self):
        self.mm.close()
        self.file.close()

    def _index_memory(self):
        self.ranges = []  # (início, tamanho, offset no arquivo)
        if MEMORY_LIST in self.streams:  # dump seletivo: descritores de 32 bits
            rva, _ = self.streams[MEMORY_LIST]
            (n,) = struct.unpack_from("<I", self.mm, rva)
            for i in range(n):
                start, size, data_rva = struct.unpack_from("<QII", self.mm, rva + 4 + 16 * i)
                self.ranges.append((start, size, data_rva))
        if MEMORY64_LIST in self.streams:  # dump completo
            rva, _ = self.streams[MEMORY64_LIST]
            n, base_rva = struct.unpack_from("<QQ", self.mm, rva)
            off = base_rva
            for i in range(n):
                start, size = struct.unpack_from("<QQ", self.mm, rva + 16 + 16 * i)
                self.ranges.append((start, size, off))
                off += size
        self.ranges.sort()
        self.starts = [r[0] for r in self.ranges]

    def read(self, address: int, size: int) -> bytes | None:
        """Bytes em [address, address+size) se o dump tiver tudo, senão None."""
        out = bytearray()
        while size > 0:
            i = bisect.bisect_right(self.starts, address) - 1
            if i < 0:
                return None
            start, length, off = self.ranges[i]
            if address >= start + length:
                return None
            take = min(size, start + length - address)
            out += self.mm[off + address - start: off + address - start + take]
            address += take
            size -= take
        return bytes(out)

    def read_upto(self, address: int, size: int) -> bytes:
        """Como read, mas devolve o trecho contíguo disponível a partir de address."""
        out = bytearray()
        while size > 0:
            i = bisect.bisect_right(self.starts, address) - 1
            if i < 0:
                break
            start, length, off = self.ranges[i]
            if address >= start + length:
                break
            take = min(size, start + length - address)
            out += self.mm[off + address - start: off + address - start + take]
            address += take
            size -= take
        return bytes(out)

    def string(self, rva: int) -> str:
        (length,) = struct.unpack_from("<I", self.mm, rva)
        return self.mm[rva + 4: rva + 4 + length].decode("utf-16-le", "replace")

    def modules(self):
        rva, _ = self.streams[MODULE_LIST]
        (n,) = struct.unpack_from("<I", self.mm, rva)
        mods = []
        for i in range(n):
            base, size, _ck, stamp, name_rva = struct.unpack_from("<QIIII", self.mm, rva + 4 + 108 * i)
            mods.append((base, size, Path(self.string(name_rva)).name, stamp))
        return sorted(mods)

    def threads(self):
        rva, _ = self.streams[THREAD_LIST]
        (n,) = struct.unpack_from("<I", self.mm, rva)
        out = []
        for i in range(n):
            p = rva + 4 + 48 * i
            tid = struct.unpack_from("<I", self.mm, p)[0]
            stack_start, stack_size = struct.unpack_from("<QI", self.mm, p + 24)
            ctx_size, ctx_rva = struct.unpack_from("<II", self.mm, p + 40)
            out.append((tid, stack_start, stack_size, ctx_rva))
        return out

    def thread_names(self):
        names = {}
        if THREAD_NAMES in self.streams:
            rva, _ = self.streams[THREAD_NAMES]
            (n,) = struct.unpack_from("<I", self.mm, rva)
            for i in range(n):
                tid, name_rva = struct.unpack_from("<IQ", self.mm, rva + 4 + 12 * i)
                names[tid] = self.string(name_rva)
        return names

    def exception(self):
        if EXCEPTION not in self.streams:
            return None
        rva, _ = self.streams[EXCEPTION]
        tid = struct.unpack_from("<I", self.mm, rva)[0]
        code, _flags, _rec, addr, nparams = struct.unpack_from("<IIQQI", self.mm, rva + 8)
        params = struct.unpack_from("<15Q", self.mm, rva + 8 + 32)[:nparams]
        ctx_rva = struct.unpack_from("<I", self.mm, rva + 8 + 152 + 4)[0]
        return tid, code, addr, params, ctx_rva


def call_before(code: bytes) -> bool:
    """`code` são os 7 bytes antes de um endereço de retorno: termina num call?"""
    if len(code) == 7 and code[2] == 0xE8:  # call rel32
        return True
    for k in range(2, 8):  # call r/m64: FF /2
        if k > len(code) or code[-k] != 0xFF:
            continue
        modrm = code[-k + 1]
        if (modrm >> 3) & 7 != 2:
            continue
        mod, rm = modrm >> 6, modrm & 7
        length = 2
        if mod != 3 and rm == 4:
            length += 1
            if mod == 0 and k - 2 >= 1 and (code[-k + 2] & 7) == 5:
                length += 4
        if mod == 1:
            length += 1
        elif mod == 2 or (mod == 0 and rm == 5):
            length += 4
        if length == k:
            return True
    return False


class Symbols:
    def __init__(self, dump: Dump):
        self.dump = dump
        self.mods = dump.modules()
        self.mod_starts = [m[0] for m in self.mods]
        self.table, self.table_starts, self.exe = [], [], None
        for base, size, name, _ in self.mods:
            if name.lower() == "genrex.exe":
                self.exe = (base, size)
                image = dump.read(base, size)
                if image:
                    _pref, secs = symbolize_crash.read_sections(image)
                    rows = symbolize_crash.find_table(image, base, secs, size, mapped=True)
                    self.table = sorted(rows)
                    self.table_starts = [r for r, _ in self.table]

    def module_of(self, address: int):
        i = bisect.bisect_right(self.mod_starts, address) - 1
        if i >= 0:
            base, size, name, _ = self.mods[i]
            if address < base + size:
                return base, name
        return None

    def describe(self, address: int) -> str:
        mod = self.module_of(address)
        if not mod:
            return f"0x{address:016x}"
        base, name = mod
        rva = address - base
        if self.exe and base == self.exe[0] and self.table:
            i = bisect.bisect_right(self.table_starts, rva) - 1
            if i >= 0:
                frva, guest = self.table[i]
                return f"sub_{guest:08X} +0x{rva - frva:X}"
        return f"{name}+0x{rva:x}"

    def is_guest(self, text: str) -> bool:
        return text.startswith("sub_")


def walk(dump: Dump, syms: Symbols, rsp: int, stack_end: int, limit: int):
    frames = []
    scan_end = min(stack_end, rsp + 256 * 1024) if stack_end > rsp else rsp + 64 * 1024
    data = dump.read_upto(rsp, scan_end - rsp)
    for off in range(0, len(data) - 7, 8):
        value = struct.unpack_from("<Q", data, off)[0]
        if not syms.module_of(value):
            continue
        before = dump.read(value - 7, 7)
        if before and call_before(before):
            text = syms.describe(value)
            if not frames or frames[-1] != text:
                frames.append(text)
            if len(frames) >= limit:
                break
    return frames


def guest_to_host(guest: int, guest_base: int) -> int:
    """Endereço guest -> host. 0xA0000000+ são janelas da RAM física (a 0xE0000000
    começa 0x1000 adiante); o dump guarda a RAM física uma vez só, na visão física."""
    if guest >= 0xA0000000:
        return guest_base + PHYSICAL_OFFSET + (guest & 0x1FFFFFFF) + (0x1000 if guest >= 0xE0000000 else 0)
    return guest_base + guest


def hexdump(dump: Dump, guest: int, length: int, guest_base: int):
    data = dump.read(guest_to_host(guest, guest_base), length)
    if data is None:
        print(f"  guest {guest:08X}: fora do dump")
        return
    for off in range(0, len(data), 16):
        words = " ".join(data[off + i: off + i + 4].hex().upper() for i in range(0, min(16, len(data) - off), 4))
        print(f"  {guest + off:08X}  {words}")


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("dump", type=Path)
    ap.add_argument("--all", action="store_true")
    ap.add_argument("--frames", type=int, default=20)
    ap.add_argument("--guest", action="append", default=[])
    ap.add_argument("--guest-base", type=lambda s: int(s, 0), default=DEFAULT_GUEST_BASE)
    args = ap.parse_args(argv)

    dump = Dump(args.dump)
    try:
        syms = Symbols(dump)
        print(f"{args.dump.name}: {len(dump.threads())} threads, {len(syms.table)} funções do jogo mapeadas")
        exc = dump.exception()
        fault_tid = None
        if exc:
            fault_tid, code, addr, params, _ = exc
            line = f"exceção {EXCEPTION_NAMES.get(code, hex(code))} em {syms.describe(addr)}"
            if code == 0xC0000005 and len(params) >= 2:
                kind = {0: "leitura", 1: "escrita", 8: "execução"}.get(params[0], "?")
                fa = params[1]
                line += f"; {kind} de 0x{fa:x}"
                if args.guest_base <= fa < args.guest_base + 0x100000000:
                    line += f" (guest {fa - args.guest_base:08X})"
                elif 0 <= fa - args.guest_base - PHYSICAL_OFFSET < 0x20000000:
                    line += f" (RAM física do guest +0x{fa - args.guest_base - PHYSICAL_OFFSET:X})"
            print(line + f"; thread {fault_tid}")
        names = dump.thread_names()
        threads = sorted(dump.threads(), key=lambda t: t[0] != fault_tid)
        shown = hidden = 0
        for tid, stack_start, stack_size, ctx_rva in threads:
            if exc and tid == fault_tid:
                ctx_rva = exc[4]
            rip = struct.unpack_from("<Q", dump.mm, ctx_rva + CTX_RIP)[0]
            rsp = struct.unpack_from("<Q", dump.mm, ctx_rva + CTX_RSP)[0]
            frames = walk(dump, syms, rsp, stack_start + stack_size, args.frames)
            here = syms.describe(rip)
            has_guest = syms.is_guest(here) or any(syms.is_guest(f) for f in frames)
            if not (args.all or has_guest or tid == fault_tid):
                hidden += 1
                continue
            shown += 1
            mark = "  <== FALHA" if tid == fault_tid else ""
            name = f" \"{names[tid]}\"" if names.get(tid) else ""
            print(f"\n== thread {tid}{name}{mark}")
            print(f"   agora: {here}")
            for f in frames:
                print(f"   {f}")
        if hidden:
            print(f"\n({hidden} threads sem funções do jogo na pilha; --all para ver)")
        for spec in args.guest:
            addr, _, length = spec.partition(":")
            print(f"\nmemória guest {spec}:")
            hexdump(dump, int(addr, 0), int(length, 0) if length else 0x40, args.guest_base)
    finally:
        dump.close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
