"""Checagem estática do código gerado pelo rexglue codegen (generated/default/*.cpp).

Acha, sem compilar, defeitos que o compilador só mostraria arquivo por arquivo:
- `goto loc_X` para um rótulo que não existe na mesma função (função cortada ou
  alvo de tabela de salto fora da função);
- `REXCPU_FATAL("Jump target ... unresolved/classified ...")` emitido pelo codegen;
- `__builtin_trap(); // ERROR - detected jump to null value` (caso de switch nulo).

Saída: um resumo por tipo e, com --json, a lista completa. Código 0 = nenhum
goto quebrado; 3 = há gotos quebrados; 1 = erro de uso.

Uso: py -3.13 -I scripts/check_generated.py [pasta] [--json saida.json]
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

FUNC_RE = re.compile(r"^DEFINE_REX_FUNC\((?P<name>\w+)\)\s*\{", re.M)
LABEL_RE = re.compile(r"^(loc_[0-9A-F]+):", re.M)
GOTO_RE = re.compile(r"\bgoto (loc_[0-9A-F]+);")
FATAL_RE = re.compile(r'REXCPU_FATAL\("(Jump target[^"]*)"\)')
NULLCASE_RE = re.compile(r"__builtin_trap\(\); // ERROR - detected jump to null value")


def split_functions(text: str):
    """(nome, corpo) de cada DEFINE_REX_FUNC; o corpo vai até a chave que fecha a função."""
    for m in FUNC_RE.finditer(text):
        depth, i = 1, m.end()
        n = len(text)
        while depth and i < n:
            c = text[i]
            if c == "{":
                depth += 1
            elif c == "}":
                depth -= 1
            elif c == "/" and text.startswith("//", i):
                j = text.find("\n", i)
                i = n if j < 0 else j
                continue
            elif c == '"':
                j = i + 1
                while j < n and text[j] != '"':
                    j += 2 if text[j] == "\\" else 1
                i = j
            i += 1
        yield m["name"], text[m.end():i - 1]


def check(folder: Path) -> dict:
    broken, fatals, nullcases = [], [], []
    nfuncs = 0
    for f in sorted(folder.glob("*.cpp")):
        text = f.read_text(encoding="utf-8", errors="replace")
        for name, body in split_functions(text):
            nfuncs += 1
            labels = set(LABEL_RE.findall(body))
            missing = sorted({g for g in GOTO_RE.findall(body) if g not in labels})
            if missing:
                broken.append({"file": f.name, "function": name, "missing": missing})
            for fm in FATAL_RE.finditer(body):
                fatals.append({"file": f.name, "function": name, "message": fm[1]})
            k = len(NULLCASE_RE.findall(body))
            if k:
                nullcases.append({"file": f.name, "function": name, "cases": k})
    return {"functions": nfuncs, "broken_gotos": broken, "fatal_jumps": fatals, "null_cases": nullcases}


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("folder", nargs="?", type=Path,
                    default=Path(__file__).resolve().parent.parent / "generated" / "default")
    ap.add_argument("--json", type=Path)
    a = ap.parse_args(argv)
    if not a.folder.is_dir():
        print(f"pasta não encontrada: {a.folder}", file=sys.stderr)
        return 1
    r = check(a.folder)
    print(f"funções: {r['functions']}; com goto quebrado: {len(r['broken_gotos'])}; "
          f"saltos fatais do codegen: {len(r['fatal_jumps'])}; switches com caso nulo: {len(r['null_cases'])}")
    for b in r["broken_gotos"][:50]:
        print(f"  goto quebrado: {b['function']} ({b['file']}): {', '.join(b['missing'])}")
    for x in r["fatal_jumps"][:50]:
        print(f"  fatal: {x['function']} ({x['file']}): {x['message']}")
    for x in r["null_cases"][:50]:
        print(f"  caso nulo: {x['function']} ({x['file']}): {x['cases']}")
    if a.json:
        a.json.write_text(json.dumps(r, ensure_ascii=False, indent=1), encoding="utf-8")
    return 3 if r["broken_gotos"] else 0


if __name__ == "__main__":
    sys.exit(main())
