"""Lê o relatório de erros de análise do `rexglue codegen` e propõe entradas de manifesto.

O codegen (third_party/rexglue-sdk/src/codegen/analyze.cpp, phase_validate.cpp)
imprime, quando a validação falha:

    === ANALYSIS ERRORS ===
    UnresolvedCall (N):
      0xTARGET from 0xSITE: bl 0xTARGET from 0xSITE has a target in no function
      0xTARGET from 0xSITE: b 0xTARGET from 0xSITE in sub_X has no CallEdge
    Millicode (M):
      0xADDR: <mensagem>
    Total: K errors

Regras (docs/site/pages/getting-started.md, "Fix Analysis Errors"):
- alvo de `bl` é início de função → pode entrar direto em [functions] como `{}`;
- alvo de `b` pode cair no meio de uma função → exige revisão no disassembler;
- Millicode → revisão manual (codegen-pipeline.md, "Restore Exits and Millicode").

Uso:
  py -3.13 -I scripts/codegen_errors.py <log> [--functions config/functions.toml] [--apply] [--json out.json]

--apply acrescenta só os alvos de `bl` novos ao arquivo de funções (um include
do manifesto que é nosso; o manifesto gerado pelo `rexglue init` não é tocado).
Saída: 0 = sem erros no log; 3 = há erros (com ou sem entradas aplicadas); 1 = falha de uso.
"""
from __future__ import annotations

import argparse
import datetime as _dt
import json
import re
import sys
import tomllib
from dataclasses import asdict, dataclass, field
from pathlib import Path

ANSI = re.compile(r"\x1b\[[0-9;]*m")
HEADER = re.compile(r"=== ANALYSIS ERRORS ===")
CATEGORY = re.compile(r"\b(UnresolvedCall|Millicode|Unknown) \((\d+)\):\s*$")
ENTRY_FROM = re.compile(r"\b0x([0-9A-Fa-f]{8}) from 0x([0-9A-Fa-f]{8}): (.*)$")
ENTRY = re.compile(r"\b0x([0-9A-Fa-f]{8}): (.*)$")
BRANCH = re.compile(r"^(bl|b) 0x[0-9A-Fa-f]{8} from 0x[0-9A-Fa-f]{8}(?: in (\S+))? (has a target in no function|has no CallEdge)")
TOTAL = re.compile(r"\bTotal: (\d+) errors")
FAILED = re.compile(r"Validation failed: (\d+) unresolved calls, (\d+) millicode errors")


@dataclass
class Entry:
    category: str
    address: int
    site: int | None
    message: str
    kind: str | None = None      # "bl" | "b" | None
    caller: str | None = None    # nome da função de origem (mensagem "has no CallEdge")
    reason: str | None = None    # "has a target in no function" | "has no CallEdge"


@dataclass
class Report:
    entries: list[Entry] = field(default_factory=list)
    declared_counts: dict[str, int] = field(default_factory=dict)
    total: int | None = None
    validation_failed: tuple[int, int] | None = None

    def bl_targets(self) -> dict[int, list[int]]:
        out: dict[int, list[int]] = {}
        for e in self.entries:
            if self._auto(e):
                out.setdefault(e.address, []).append(e.site or 0)
        return dict(sorted(out.items()))

    def review(self) -> list[Entry]:
        return [e for e in self.entries if not self._auto(e)]

    @staticmethod
    def _auto(e: Entry) -> bool:
        # Só "bl para fora de qualquer função" é início de função garantido.
        # "has no CallEdge" (alvo existe mas sem aresta) fica para revisão.
        return (e.category == "UnresolvedCall" and e.kind == "bl"
                and e.reason == "has a target in no function")


def parse_log(text: str) -> Report:
    rep = Report()
    in_report = False
    category = None
    for raw in text.splitlines():
        line = ANSI.sub("", raw)
        if (m := FAILED.search(line)):
            rep.validation_failed = (int(m.group(1)), int(m.group(2)))
        if HEADER.search(line):
            # Um log pode ter várias execuções; vale o último relatório.
            in_report, category = True, None
            rep.entries.clear()
            rep.declared_counts.clear()
            rep.total = None
            continue
        if not in_report:
            continue
        if (m := TOTAL.search(line)):
            rep.total = int(m.group(1))
            in_report = False
            continue
        if (m := CATEGORY.search(line)):
            category = m.group(1)
            rep.declared_counts[category] = int(m.group(2))
            continue
        if category is None:
            continue
        if (m := ENTRY_FROM.search(line)):
            addr, site, msg = int(m.group(1), 16), int(m.group(2), 16), m.group(3).strip()
        elif (m := ENTRY.search(line)):
            addr, site, msg = int(m.group(1), 16), None, m.group(2).strip()
        else:
            continue
        e = Entry(category, addr, site, msg)
        if (b := BRANCH.match(msg)):
            e.kind, e.caller, e.reason = b.group(1), b.group(2), b.group(3)
        rep.entries.append(e)
    return rep


def declared_functions(path: Path) -> set[int]:
    """Endereços já declarados em [functions] do arquivo (chaves hex, com ou sem 0x)."""
    if not path.exists():
        return set()
    data = tomllib.loads(path.read_text(encoding="utf-8"))
    out = set()
    for key in (data.get("functions") or {}):
        k = key.lower()
        out.add(int(k[2:] if k.startswith("0x") else k, 16))
    return out


FUNCTIONS_HEADER = """\
# Funções que a análise do codegen não encontra sozinha.
# Incluído pelo genrex_manifest.toml ([entrypoint].includes). Formato:
# docs/site/pages/reference/manifest.md, seção [functions].
# Entradas "{}" vieram de alvos de `bl` (início de função por definição),
# acrescentadas por scripts/codegen_errors.py --apply; o comentário guarda a origem.

[functions]
"""


def apply_bl_targets(path: Path, targets: dict[int, list[int]], stamp: str) -> list[int]:
    have = declared_functions(path)
    new = [a for a in targets if a not in have]
    if not new:
        return []
    text = path.read_text(encoding="utf-8") if path.exists() else FUNCTIONS_HEADER
    if "[functions]" not in text:
        text = text.rstrip("\n") + "\n\n[functions]\n"
    if not text.endswith("\n"):
        text += "\n"
    lines = []
    for a in new:
        sites = ", ".join(f"0x{s:08X}" for s in sorted(set(targets[a]))[:4])
        more = "" if len(set(targets[a])) <= 4 else f" (+{len(set(targets[a])) - 4})"
        lines.append(f"0x{a:08X} = {{}}  # bl de {sites}{more}; codegen {stamp}")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text + "\n".join(lines) + "\n", encoding="utf-8")
    return new


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("log", type=Path)
    ap.add_argument("--functions", type=Path, default=Path("config/functions.toml"))
    ap.add_argument("--apply", action="store_true", help="acrescenta os alvos de bl novos ao arquivo de funções")
    ap.add_argument("--json", type=Path, help="grava o relatório em JSON")
    args = ap.parse_args(argv)

    if not args.log.exists():
        print(f"log não encontrado: {args.log}", file=sys.stderr)
        return 1
    rep = parse_log(args.log.read_text(encoding="utf-8", errors="replace"))
    bl = rep.bl_targets()
    review = rep.review()

    if not rep.entries:
        msg = "sem relatório de erros de análise no log"
        if rep.validation_failed:
            msg += f" (mas há 'Validation failed' {rep.validation_failed})"
        print(msg)
        result = {"errors": 0, "validation_failed": rep.validation_failed}
        if args.json:
            args.json.write_text(json.dumps(result, indent=2), encoding="utf-8")
        return 3 if rep.validation_failed else 0

    print(f"erros: {len(rep.entries)} (declarado: {rep.total}) por categoria: {rep.declared_counts}")
    print(f"alvos de bl sem função: {len(bl)} endereço(s) únicos")
    print(f"para revisão manual (b / millicode): {len(review)}")
    for e in review[:50]:
        site = f" de 0x{e.site:08X}" if e.site is not None else ""
        print(f"  [{e.category}] 0x{e.address:08X}{site}: {e.message}")
    if len(review) > 50:
        print(f"  ... +{len(review) - 50}")

    applied: list[int] = []
    if args.apply and bl:
        stamp = _dt.datetime.now().strftime("%Y-%m-%d %H:%M")
        applied = apply_bl_targets(args.functions, bl, stamp)
        print(f"aplicado em {args.functions}: {len(applied)} nova(s) entrada(s)"
              + ("" if len(applied) == len(bl) else f" ({len(bl) - len(applied)} já existiam)"))
    elif bl:
        have = declared_functions(args.functions)
        pending = [a for a in bl if a not in have]
        print(f"proposta para [functions] ({len(pending)} nova(s); use --apply):")
        for a in pending[:50]:
            print(f"  0x{a:08X} = {{}}")

    if args.json:
        result = {
            "errors": len(rep.entries),
            "declared_counts": rep.declared_counts,
            "total": rep.total,
            "bl_targets": {f"0x{a:08X}": [f"0x{s:08X}" for s in v] for a, v in bl.items()},
            "review": [dict(asdict(e), address=f"0x{e.address:08X}",
                            site=None if e.site is None else f"0x{e.site:08X}") for e in review],
            "applied": [f"0x{a:08X}" for a in applied],
        }
        args.json.write_text(json.dumps(result, indent=2, ensure_ascii=False), encoding="utf-8")
    return 3


if __name__ == "__main__":
    sys.exit(main())
