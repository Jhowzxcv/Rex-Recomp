#!/usr/bin/env python3
"""Identifica e valida os arquivos originais do jogo (só leitura).

Uso:
    py -3.13 -I scripts/inspect_game.py <caminho> [--json saida.json] [--no-hash]

<caminho> pode ser:
  - um default.xex (ou outro .xex);
  - a pasta do jogo extraída (procura default.xex dentro);
  - uma imagem de disco (.iso / XGD): confere a assinatura GDFX
    "MICROSOFT*XBOX*MEDIA" e informa o offset da partição do jogo.
    Para extrair, use `rexglue vfs dump` (ver docs/REVERSE_ENGINEERING.md).

Lê só os cabeçalhos opcionais do XEX2, que não são criptografados: Title ID,
Media ID, versão, disco, endereço base, entry point, bibliotecas importadas
(xboxkrnl/xam) e bibliotecas estáticas do XDK. Nada é modificado nem enviado.

Referência de formato: Xenia (src/xenia/kernel/util/xex2_info.h).
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import struct
import sys
import zlib
from pathlib import Path

# Chaves dos cabeçalhos opcionais do XEX2
H_RESOURCE_INFO = 0x000002FF
H_FILE_FORMAT_INFO = 0x000003FF
H_BASE_REFERENCE = 0x00000405
H_BOUNDING_PATH = 0x000080FF
H_ORIGINAL_BASE_ADDRESS = 0x00010001
H_ENTRY_POINT = 0x00010100
H_IMAGE_BASE_ADDRESS = 0x00010201
H_IMPORT_LIBRARIES = 0x000103FF
H_CHECKSUM_TIMESTAMP = 0x00018002
H_ORIGINAL_PE_NAME = 0x000183FF
H_STATIC_LIBRARIES = 0x000200FF
H_TLS_INFO = 0x00020104
H_DEFAULT_STACK_SIZE = 0x00020200
H_DEFAULT_FS_CACHE_SIZE = 0x00020301
H_DEFAULT_HEAP_SIZE = 0x00020401
H_SYSTEM_FLAGS = 0x00030000
H_EXECUTION_INFO = 0x00040006
H_TITLE_WORKSPACE_SIZE = 0x00040201
H_GAME_RATINGS = 0x00040310
H_LAN_KEY = 0x00040404
H_MULTIDISC_MEDIA_IDS = 0x000406FF
H_ALTERNATE_TITLE_IDS = 0x000407FF
H_ADDITIONAL_TITLE_MEMORY = 0x00040801
H_EXPORTS_BY_NAME = 0x00E10402

KEY_NAMES = {v: k[2:] for k, v in globals().items() if k.startswith("H_")}

GDFX_MAGIC = b"MICROSOFT*XBOX*MEDIA"
# Mesmos offsets da partição de jogo que o ReXGlue procura
# (third_party/rexglue-sdk/src/filesystem/gdfx.cpp, kGameOffsets).
GDFX_PARTITION_OFFSETS = [0x00000000, 0x0000FB20, 0x00020600, 0x02080000, 0x0FD90000]
GDFX_MAGIC_SECTOR_OFFSET = 32 * 2048  # kMagicSector * kSectorSize


def u32(b: bytes, off: int) -> int:
    return struct.unpack_from(">I", b, off)[0]


def u16(b: bytes, off: int) -> int:
    return struct.unpack_from(">H", b, off)[0]


def cstr(b: bytes, off: int, limit: int | None = None) -> str:
    end = b.find(b"\0", off, limit if limit is not None else len(b))
    if end < 0:
        end = limit if limit is not None else len(b)
    return b[off:end].decode("ascii", errors="replace")


# Dump verificado do disco de fábrica (http://redump.org/disc/56124/,
# "2 and more dumps from original media", lido em 2026-12-13).
REDUMP_REFERENCE = {
    "redump_id": 56124,
    "title": "Generator Rex: Agent of Providence (USA, Europe)",
    "serial": "AV-2221",
    "size": 7838695424,
    "crc32": "3b085625",
    "md5": "303315dadb9d008255edfbb58050d6b3",
    "sha1": "e40c236451e0bc4ea7d01a26a21c8f7fc385366b",
}


def file_hashes(path: Path) -> dict:
    sha256, sha1, md5 = hashlib.sha256(), hashlib.sha1(), hashlib.md5()
    crc = 0
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            sha256.update(chunk)
            sha1.update(chunk)
            md5.update(chunk)
            crc = zlib.crc32(chunk, crc)
    return {"sha256": sha256.hexdigest(), "sha1": sha1.hexdigest(), "md5": md5.hexdigest(),
            "crc32": f"{crc & 0xFFFFFFFF:08x}", "size": path.stat().st_size}


def compare_redump(hashes: dict) -> dict:
    """Compara uma imagem de disco inteira com o dump verificado do Redump."""
    ref = REDUMP_REFERENCE
    fields = ("size", "crc32", "md5", "sha1")
    matches = {k: hashes.get(k) == ref[k] for k in fields}
    if all(matches.values()):
        verdict = "idêntica ao disco original (Redump verificado)"
    elif hashes.get("size") != ref["size"]:
        verdict = "tamanho diferente do Redump (xiso aparada, outro formato ou modificada) — validar pelo XEX"
    else:
        verdict = "MESMO TAMANHO MAS HASH DIFERENTE — imagem alterada ou corrompida"
    return {"reference": ref, "matches": matches, "verdict": verdict}


def parse_xex(path: Path) -> dict:
    data = path.read_bytes()
    if len(data) < 0x18 or data[:4] != b"XEX2":
        raise ValueError(f"{path}: não é um XEX2 (magic {data[:4]!r})")

    info: dict = {
        "file": str(path),
        "module_flags": f"0x{u32(data, 0x04):08X}",
        "pe_data_offset": f"0x{u32(data, 0x08):08X}",
        "security_offset": f"0x{u32(data, 0x10):08X}",
    }
    header_count = u32(data, 0x14)
    info["optional_header_count"] = header_count
    headers: dict[int, int] = {}
    for i in range(header_count):
        off = 0x18 + i * 8
        if off + 8 > len(data):
            raise ValueError("tabela de cabeçalhos opcionais truncada")
        headers[u32(data, off)] = u32(data, off + 4)
    info["optional_headers"] = [
        {"key": f"0x{k:08X}", "name": KEY_NAMES.get(k, "UNKNOWN")} for k in headers
    ]

    def inline(key: int) -> int | None:
        return headers.get(key)

    if (v := inline(H_ENTRY_POINT)) is not None:
        info["entry_point"] = f"0x{v:08X}"
    if (v := inline(H_IMAGE_BASE_ADDRESS)) is not None:
        info["image_base_address"] = f"0x{v:08X}"
    if (v := inline(H_ORIGINAL_BASE_ADDRESS)) is not None:
        info["original_base_address"] = f"0x{v:08X}"
    if (v := inline(H_DEFAULT_STACK_SIZE)) is not None:
        info["default_stack_size"] = f"0x{v:08X}"
    if (v := inline(H_DEFAULT_HEAP_SIZE)) is not None:
        info["default_heap_size"] = f"0x{v:08X}"
    if (v := inline(H_TITLE_WORKSPACE_SIZE)) is not None:
        info["title_workspace_size"] = f"0x{v:08X}"
    if (v := inline(H_SYSTEM_FLAGS)) is not None:
        info["system_flags"] = f"0x{v:08X}"
    if (v := inline(H_ADDITIONAL_TITLE_MEMORY)) is not None:
        info["additional_title_memory"] = f"0x{v:08X}"

    # Execution info: media/title id, versão, disco
    if (off := headers.get(H_EXECUTION_INFO)) is not None and off + 24 <= len(data):
        media_id, version, base_version, title_id = struct.unpack_from(">IIII", data, off)
        platform, exe_type, disc_no, disc_count = struct.unpack_from(">BBBB", data, off + 16)
        savegame_id = u32(data, off + 20)

        def ver(v: int) -> str:
            return f"{v >> 28}.{(v >> 24) & 0xF}.{(v >> 8) & 0xFFFF}.{v & 0xFF}"

        info["execution_info"] = {
            "title_id": f"{title_id:08X}",
            "media_id": f"{media_id:08X}",
            "version": ver(version),
            "base_version": ver(base_version),
            "platform": platform,
            "executable_type": exe_type,
            "disc_number": disc_no,
            "disc_count": disc_count,
            "savegame_id": f"{savegame_id:08X}",
        }

    if (off := headers.get(H_ORIGINAL_PE_NAME)) is not None and off + 4 <= len(data):
        size = u32(data, off)
        info["original_pe_name"] = cstr(data, off + 4, min(len(data), off + size))

    if (off := headers.get(H_TLS_INFO)) is not None and off + 16 <= len(data):
        slots, raw_addr, data_size, raw_size = struct.unpack_from(">IIII", data, off)
        info["tls_info"] = {
            "slot_count": slots,
            "raw_data_address": f"0x{raw_addr:08X}",
            "data_size": data_size,
            "raw_data_size": raw_size,
        }

    # Bibliotecas estáticas do XDK (versão do XDK e componentes linkados)
    if (off := headers.get(H_STATIC_LIBRARIES)) is not None and off + 4 <= len(data):
        size = u32(data, off)
        libs = []
        p, end = off + 4, min(len(data), off + size)
        approval_names = {0: "unapproved", 1: "possible", 2: "approved", 3: "expired"}
        while p + 16 <= end:
            # XEXOptStaticLibrary: name[8], be16 major, be16 minor, be16 build, u8 approval, u8 qfe
            name = cstr(data, p, p + 8)
            major, minor, build = struct.unpack_from(">HHH", data, p + 8)
            approval, qfe = data[p + 14], data[p + 15]
            libs.append({
                "name": name,
                "version": f"{major}.{minor}.{build}.{qfe}",
                "approval": approval_names.get(approval, str(approval)),
            })
            p += 16
        info["static_libraries"] = libs

    # Bibliotecas importadas (xboxkrnl.exe, xam.xex, ...)
    if (off := headers.get(H_IMPORT_LIBRARIES)) is not None and off + 12 <= len(data):
        # XEXOptImportLibraries: be32 size (total), be32 string_table.size, be32 string_table.count
        size, strtab_size, _name_count = struct.unpack_from(">III", data, off)
        end_of_header = min(len(data), off + size)
        strtab_off = off + 12
        # Tabela limitada ao cabeçalho e ao arquivo: um XEX malformado com strtab_size
        # enorme não pode fazer o laço andar além dos dados (revisão do Codex, 13/12).
        strtab_end = min(strtab_off + strtab_size, end_of_header)
        names: list[str] = []
        p = strtab_off
        while p < strtab_end:
            s = cstr(data, p, strtab_end)
            if s:
                names.append(s)
                p += len(s) + 1
                while p < strtab_end and data[p] == 0:
                    p += 1
            else:
                p += 1
        imports = []
        p = strtab_end
        # XEXImportLibraryHeader repetido até o fim do cabeçalho
        while p + 0x28 <= end_of_header:
            lib_size = u32(data, p)
            lib_id, version, version_min = struct.unpack_from(">III", data, p + 0x18)
            name_index, count = struct.unpack_from(">HH", data, p + 0x24)
            imports.append({
                "name": names[name_index] if name_index < len(names) else f"#{name_index}",
                "version": f"0x{version:08X}",
                "version_min": f"0x{version_min:08X}",
                "import_record_count": count,
            })
            if lib_size == 0:
                break
            p += lib_size
        info["import_libraries"] = imports

    # Informação de segurança: endereço de carga e tamanho da imagem
    sec = u32(data, 0x10)
    if sec + 0x184 <= len(data):
        info["security_info"] = {
            "image_size": f"0x{u32(data, sec + 0x04):08X}",
            "image_flags": f"0x{u32(data, sec + 0x10C):08X}",
            "load_address": f"0x{u32(data, sec + 0x110):08X}",
            "region": f"0x{u32(data, sec + 0x178):08X}",
            "allowed_media_types": f"0x{u32(data, sec + 0x17C):08X}",
            "page_descriptor_count": u32(data, sec + 0x180),
        }

    if (off := headers.get(H_FILE_FORMAT_INFO)) is not None and off + 8 <= len(data):
        enc, comp = struct.unpack_from(">HH", data, off + 4)
        info["file_format"] = {
            "encryption": {0: "none", 1: "normal"}.get(enc, str(enc)),
            "compression": {0: "none", 1: "basic", 2: "normal(LZX)", 3: "delta"}.get(comp, str(comp)),
        }
    return info


def probe_disc_image(path: Path) -> dict:
    result = {"file": str(path), "gdfx": None}
    size = path.stat().st_size
    with path.open("rb") as f:
        for base in GDFX_PARTITION_OFFSETS:
            off = base + GDFX_MAGIC_SECTOR_OFFSET
            if off + len(GDFX_MAGIC) > size:
                continue
            f.seek(off)
            if f.read(len(GDFX_MAGIC)) == GDFX_MAGIC:
                kind = {0x0: "XISO extraído (partição única)", 0x02080000: "XGD3",
                        0x0FD90000: "XGD2"}.get(base, "outro")
                result["gdfx"] = {"partition_offset": f"0x{base:08X}", "layout": kind}
                break
    return result


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("path", type=Path)
    ap.add_argument("--json", type=Path, help="grava o resultado em JSON")
    ap.add_argument("--no-hash", action="store_true", help="não calcula hashes (mais rápido)")
    args = ap.parse_args()

    target: Path = args.path
    out: dict = {}
    if target.is_dir():
        xexes = sorted(p for p in target.rglob("*") if p.suffix.lower() == ".xex")
        if not xexes:
            print(f"nenhum .xex em {target}", file=sys.stderr)
            return 1
        out["xex"] = [parse_xex(p) for p in xexes]
        if not args.no_hash:
            files = sorted(p for p in target.rglob("*") if p.is_file())
            out["files"] = {str(p.relative_to(target)).replace(os.sep, "/"): file_hashes(p) for p in files}
            out["total_size"] = sum(v["size"] for v in out["files"].values())
    elif target.suffix.lower() == ".xex":
        out["xex"] = [parse_xex(target)]
        if not args.no_hash:
            out["xex"][0]["hashes"] = file_hashes(target)
    else:
        out["disc_image"] = probe_disc_image(target)
        if not args.no_hash:
            out["disc_image"]["hashes"] = file_hashes(target)
            out["disc_image"]["redump"] = compare_redump(out["disc_image"]["hashes"])

    text = json.dumps(out, indent=2, ensure_ascii=False)
    if args.json:
        args.json.write_text(text, encoding="utf-8")
    print(text)
    return 0


if __name__ == "__main__":
    sys.exit(main())
