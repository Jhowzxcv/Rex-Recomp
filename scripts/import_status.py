"""Cruza as importações do jogo com o estado de cada export no ReXGlue SDK.

Fonte das importações: a tabela de módulo que o Xenia escreve no log
("   F 82000600 8317712C 2DC ( 732)    XamShowMessageBoxUIEx", "!!" marca
export que o Xenia não implementa). Fonte do estado no SDK: o código em
src/kernel/{xam,xboxkrnl}:

- ``REX_EXPORT_STUB(__imp__X)`` / ``REX_EXPORT_STUB_RETURN(__imp__X, v)``:
  stub do SDK (só registra; o retorno é fixo ou o que estiver em r3);
- ``REX_EXPORT(__imp__X, ns::Y_entry)``: implementado, a não ser que o corpo de
  ``Y_entry`` só chame ``REX_KERNEL_STUB`` (então conta como stub);
- ausente: o SDK não exporta (a chamada cai no tratamento de import faltante).

Uso: py -3.13 -I scripts/import_status.py <xenia.log> [--sdk DIR] [--md SAIDA] [--json SAIDA]
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

IMPORT_RE = re.compile(
    r"^\s+(?P<kind>[FV]) (?P<thunk>[0-9A-F]{8})\s+(?:[0-9A-F]{8}\s+)?(?P<ord>[0-9A-F]{3}) \(\s*\d+\)\s+(?P<miss>!! )?\s*(?P<name>\S+)\s*$")
SETVAR_RE = re.compile(r"SetVariable\(\s*0x(?P<ord>[0-9A-Fa-f]+)")
MODULE_RE = re.compile(r"^\s*(?P<mod>xam|xboxkrnl)(?:\.xex|\.exe)? - \d+ imports\s*$")
EXPORT_RE = re.compile(
    r"REX_(?:EXPORT|EXPORT_NO_STOP_CHECK|XAM_BODY)\(__imp__(?P<name>[A-Za-z0-9_]+),\s*(?P<target>[A-Za-z0-9_:]+)\)")
STUB_RE = re.compile(r"REX_EXPORT_STUB(?:_RETURN)?\(__imp__(?P<name>[A-Za-z0-9_]+)")
RAW_RE = re.compile(r"REX_HOOK_RAW\(__imp__(?P<name>[A-Za-z0-9_]+)")
FORWARD_RE = re.compile(r"REX_XAM_FORWARD\(__imp__(?P<name>[A-Za-z0-9_]+)\)")
STUB_ONLY_RE = re.compile(r"((REX_KERNEL_STUB|REX_XAM_STUB)\([^;]*\);\s*)+(return[^;]*;\s*)?")


def parse_imports(log: Path) -> list[dict]:
    out, mod = [], None
    for line in log.read_text(encoding="utf-8", errors="replace").splitlines():
        m = MODULE_RE.match(line)
        if m:
            mod = {"xam": "xam.xex", "xboxkrnl": "xboxkrnl.exe"}[m["mod"]]
            continue
        m = IMPORT_RE.match(line)
        if m and mod:
            out.append({"module": mod, "kind": m["kind"], "ordinal": int(m["ord"], 16),
                        "name": m["name"], "xenia": "não implementado" if m["miss"] else "implementado"})
    return out


def function_bodies(text: str) -> dict[str, str]:
    """Corpo (texto entre chaves balanceadas) de cada função `void|... Nome_entry(...) {`."""
    bodies = {}
    for m in re.finditer(r"\b([A-Za-z0-9_]+_entry)\s*\([^;{]*\)\s*\{", text):
        depth, i = 1, m.end()
        while depth and i < len(text):
            depth += {"{": 1, "}": -1}.get(text[i], 0)
            i += 1
        bodies[m.group(1)] = text[m.end():i - 1]
    return bodies


def sdk_status(sdk: Path) -> dict[str, dict]:
    status: dict[str, dict] = {}
    files = list((sdk / "src" / "kernel").rglob("*.cpp")) + list((sdk / "src" / "xam").rglob("*.cpp"))
    bodies: dict[str, tuple[str, Path]] = {}
    texts = {}
    for f in files:
        t = f.read_text(encoding="utf-8", errors="replace")
        texts[f] = t
        for k, v in function_bodies(t).items():
            bodies.setdefault(k, (v, f))
    for f, t in texts.items():
        rel = f.relative_to(sdk).as_posix()
        for m in FORWARD_RE.finditer(t):
            status.setdefault(m["name"], {"sdk": "encaminhado sem corpo", "file": rel})
        for m in STUB_RE.finditer(t):
            status[m["name"]] = {"sdk": "stub", "file": rel}
        for m in RAW_RE.finditer(t):
            status[m["name"]] = {"sdk": "implementado", "file": rel}
        for m in EXPORT_RE.finditer(t):
            fn = m["target"].split("::")[-1]
            body = bodies.get(fn, ("", f))[0]
            # Blocos /* */ (podem ter várias linhas) e depois // até o fim da linha; com
            # re.S num padrão só, "//.*" engolia o resto do corpo (revisão do Codex, 13/12).
            code = re.sub(r"/\*.*?\*/", "", body, flags=re.S)
            code = re.sub(r"//[^\r\n]*", "", code).strip()
            only_stub = bool(code) and STUB_ONLY_RE.fullmatch(code) is not None
            status[m["name"]] = {"sdk": "stub (só log)" if only_stub else "implementado", "file": rel}
    return status


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("log", type=Path)
    ap.add_argument("--sdk", type=Path, default=Path(__file__).resolve().parent.parent / "third_party" / "rexglue-sdk")
    ap.add_argument("--md", type=Path)
    ap.add_argument("--json", type=Path)
    a = ap.parse_args(argv)
    imports = parse_imports(a.log)
    if not imports:
        print("nenhuma importação encontrada no log", file=sys.stderr)
        return 1
    st = sdk_status(a.sdk)
    # Variáveis do kernel: o SDK preenche por ordinal com SetVariable(0x...); sem isso
    # GetVariable devolve 0 e o jogo lê um ponteiro nulo.
    setvars = {int(m["ord"], 16) for f in (a.sdk / "src").rglob("*.cpp")
               for m in SETVAR_RE.finditer(f.read_text(encoding="utf-8", errors="replace"))}
    for imp in imports:
        if imp["kind"] == "V":
            ok = imp["ordinal"] in setvars
            imp.update({"sdk": "implementado" if ok else "variável não preenchida", "file": ""})
        else:
            imp.update(st.get(imp["name"], {"sdk": "ausente", "file": ""}))
    counts: dict[str, int] = {}
    for imp in imports:
        key = f'{imp["module"]}: {imp["sdk"]}'
        counts[key] = counts.get(key, 0) + 1
    for k in sorted(counts):
        print(f"{counts[k]:4d}  {k}")
    if a.json:
        a.json.write_text(json.dumps(imports, ensure_ascii=False, indent=1), encoding="utf-8")
    if a.md:
        rows = ["| Módulo | Ord. | Tipo | Nome | SDK | Xenia | Arquivo do SDK |", "|---|---:|---|---|---|---|---|"]
        order = {"ausente": 0, "variável não preenchida": 0, "encaminhado sem corpo": 1, "stub": 2, "stub (só log)": 3, "implementado": 4}
        for imp in sorted(imports, key=lambda i: (order[i["sdk"]], i["module"], i["name"])):
            rows.append(f'| {imp["module"]} | {imp["ordinal"]} | {imp["kind"]} | `{imp["name"]}` | {imp["sdk"]} | {imp["xenia"]} | {imp["file"]} |')
        a.md.write_text("\n".join(rows) + "\n", encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit(main())
