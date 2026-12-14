# Rex-Recomp — Jhowzxcv
"""Traduz os endereços de um crash report do genrex para funções do guest.

O exe guarda a tabela kPPCFuncMappings ({u32 guest, ponteiro host}). Este
script acha a tabela no PE, inverte (host -> guest) e, para cada linha
"(genrex.exe+0x...)" do log, mostra a função recompilada que contém o
endereço (sub_XXXXXXXX) e o deslocamento dentro dela.

Uso: py -3.13 -I scripts/symbolize_crash.py <genrex.exe> <log> [<log> ...]
"""
from __future__ import annotations

import bisect
import re
import struct
import sys
from pathlib import Path

FRAME_RE = re.compile(r"genrex\.exe\+0x([0-9a-fA-F]+)")


def read_sections(data: bytes):
    pe = struct.unpack_from("<I", data, 0x3C)[0]
    if data[pe:pe + 4] != b"PE\0\0":
        raise ValueError("não é um PE")
    nsec = struct.unpack_from("<H", data, pe + 6)[0]
    opt_size = struct.unpack_from("<H", data, pe + 20)[0]
    opt = pe + 24
    if struct.unpack_from("<H", data, opt)[0] != 0x20B:
        raise ValueError("esperado PE32+")
    image_base = struct.unpack_from("<Q", data, opt + 24)[0]
    secs = []
    off = opt + opt_size
    for i in range(nsec):
        name = data[off:off + 8].rstrip(b"\0").decode("ascii", "replace")
        vsize, va, rsize, rptr = struct.unpack_from("<IIII", data, off + 8)
        secs.append((name, va, vsize, rptr, rsize))
        off += 40
    return image_base, secs


def find_table(data: bytes, image_base: int, secs, image_size: int, mapped: bool = False):
    """Acha a maior sequência de entradas {u32 guest crescente, u32 0, u64 ptr no exe}.

    mapped=True: `data` é a imagem carregada (seções nos seus RVAs, ponteiros já
    relocados para `image_base`), como sai de um dump de memória.
    """
    lo, hi = image_base, image_base + image_size
    best = (0, 0)
    for name, va, vsize, rptr, rsize in secs:
        if name not in (".rdata", ".data"):
            continue
        start = va if mapped else rptr
        end = start + (vsize if mapped else min(vsize, rsize)) - 16
        end = min(end, len(data) - 16)
        pos = start
        while pos <= end:
            g, pad, h = struct.unpack_from("<IIQ", data, pos)
            if 0x82000000 <= g < 0x84000000 and pad == 0 and lo <= h < hi:
                start, prev, n = pos, g, 1
                p = pos + 16
                while p <= end:
                    g2, pad2, h2 = struct.unpack_from("<IIQ", data, p)
                    if pad2 != 0 or not (lo <= h2 < hi) or g2 <= prev:
                        break
                    prev, n, p = g2, n + 1, p + 16
                if n > best[1]:
                    best = (start, n)
                pos = p if n > 1 else pos + 8
            else:
                pos += 8
    if best[1] < 1000:
        raise ValueError("tabela kPPCFuncMappings não encontrada")
    start, n = best
    rows = [struct.unpack_from("<IIQ", data, start + 16 * i) for i in range(n)]
    return [(h - image_base, g) for g, _, h in rows]


def main(argv: list[str]) -> int:
    if len(argv) < 3:
        print(__doc__)
        return 2
    exe = Path(argv[1])
    data = exe.read_bytes()
    image_base, secs = read_sections(data)
    image_size = max(va + vs for _, va, vs, _, _ in secs)
    table = sorted(find_table(data, image_base, secs, image_size))
    starts = [r for r, _ in table]
    print(f"{exe.name}: {len(table)} funções mapeadas")
    for log in argv[2:]:
        print(f"\n== {log}")
        for line in Path(log).read_text(encoding="utf-8", errors="replace").splitlines():
            m = FRAME_RE.search(line)
            if not m or " C " not in line:
                continue
            rva = int(m.group(1), 16)
            i = bisect.bisect_right(starts, rva) - 1
            where = "?"
            if i >= 0:
                frva, guest = table[i]
                where = f"sub_{guest:08X} +0x{rva - frva:X}"
            label = line.split(" C system ", 1)[-1].split(" t", 1)[-1].strip()
            print(f"  {label[:70]:<70} -> {where}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
