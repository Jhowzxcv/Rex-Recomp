# Generator Rex Recompiled — autor: Jhowzxcv (https://github.com/Jhowzxcv)
"""Limites de função segundo o codegen (generated/default/genrex_init.cpp).

Uso: py -3.13 -I scripts/codegen_bounds.py 0x8304FC50 [0x...]
Imprime "fn:0xINICIO-0xFIM" da função que contém cada endereço, no formato que
scripts/ghidra-decompile.ps1 aceita (fim = início da função seguinte).
"""
import bisect
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def load_starts(path: Path = ROOT / "generated" / "default" / "genrex_init.cpp") -> list[int]:
    text = path.read_text(encoding="utf-8")
    return sorted({int(m, 16) for m in re.findall(r"\{ 0x([0-9A-F]{8}), sub_", text)})


def bounds(starts: list[int], addr: int) -> tuple[int, int] | None:
    i = bisect.bisect_right(starts, addr) - 1
    if i < 0 or i + 1 >= len(starts):
        return None
    return starts[i], starts[i + 1]


def main(argv: list[str]) -> int:
    if not argv:
        print(__doc__, file=sys.stderr)
        return 64
    starts = load_starts()
    out = []
    for a in argv:
        b = bounds(starts, int(a, 16))
        if b is None:
            print(f"{a}: fora das funções do codegen", file=sys.stderr)
            continue
        out.append(f"fn:0x{b[0]:08X}-0x{b[1]:08X}")
    print(" ".join(out))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
