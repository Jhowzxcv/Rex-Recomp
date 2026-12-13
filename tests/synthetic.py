"""Dados sintéticos para testes: XEX2 mínimo e imagem GDFX (XISO) mínima.

Nada aqui vem do jogo. Os formatos seguem o que o projeto lê:
- XEX2: os cabeçalhos que scripts/inspect_game.py interpreta.
- GDFX: o que third_party/rexglue-sdk/src/filesystem/gdfx.cpp lê — descritor
  de volume no setor 32 (magic, setor e tamanho da tabela raiz, LE) e tabelas
  de diretório em árvore binária (u16 esq, u16 dir em dwords, u32 setor,
  u32 tamanho, u8 atributos, u8 tamanho do nome, nome; entrada alinhada a 4).

CLI (gera uma ISO de teste):
  py -3.13 -I tests/synthetic.py <saida.iso> [--title-id 415608AD]
"""
from __future__ import annotations

import argparse
import importlib.util
import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
_spec = importlib.util.spec_from_file_location("inspect_game", ROOT / "scripts" / "inspect_game.py")
ig = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(ig)

SECTOR = 2048
ATTR_DIRECTORY = 0x10
ATTR_NORMAL = 0x80


def build_xex(title_id: int = 0x41560999, media_id: int = 0x1234ABCD) -> bytes:
    """Monta um XEX2 mínimo com os cabeçalhos que o inspect_game.py lê."""
    headers = []  # (key, value_or_offset, payload | None)

    exec_info = struct.pack(">IIII", media_id, 0x20000500, 0x20000000, title_id)
    exec_info += struct.pack(">BBBB", 0, 0, 1, 1) + struct.pack(">I", title_id)

    static = struct.pack(">I", 4 + 16 * 2)
    static += b"XAPILIB\0" + struct.pack(">HHH", 2, 0, 21256) + bytes([2, 3])
    static += b"D3D9\0\0\0\0" + struct.pack(">HHH", 2, 0, 21256) + bytes([1, 3])

    names = b"xboxkrnl.exe\0\0\0\0" + b"xam.xex\0"  # tabela de strings alinhada a 4
    lib0 = struct.pack(">I", 0x2C + 4) + b"\0" * 20 + struct.pack(">III", 0, 0x20000500, 0x20000000)
    lib0 += struct.pack(">HH", 0, 2) + struct.pack(">II", 0x82000000, 0x82000004)
    lib1 = struct.pack(">I", 0x2C) + b"\0" * 20 + struct.pack(">III", 1, 0x20000500, 0x20000000)
    lib1 += struct.pack(">HH", 1, 1) + struct.pack(">I", 0x82000010)
    imports_body = struct.pack(">II", len(names), 2) + names + lib0 + lib1
    imports = struct.pack(">I", 4 + len(imports_body)) + imports_body

    pe_name = b"GenRex.exe\0\0"
    pe_name = struct.pack(">I", 4 + len(pe_name)) + pe_name

    headers.append((ig.H_ENTRY_POINT, 0x82123456, None))
    headers.append((ig.H_IMAGE_BASE_ADDRESS, 0x82000000, None))
    headers.append((ig.H_EXECUTION_INFO, None, exec_info))
    headers.append((ig.H_STATIC_LIBRARIES, None, static))
    headers.append((ig.H_IMPORT_LIBRARIES, None, imports))
    headers.append((ig.H_ORIGINAL_PE_NAME, None, pe_name))

    table_size = 0x18 + 8 * len(headers)
    payload = b""
    entries = b""
    for key, value, data in headers:
        if data is None:
            entries += struct.pack(">II", key, value)
        else:
            entries += struct.pack(">II", key, table_size + len(payload))
            payload += data
    security_offset = table_size + len(payload)
    security = bytearray(0x184)
    struct.pack_into(">I", security, 0x04, 0x00C00000)        # image_size
    struct.pack_into(">I", security, 0x110, 0x82000000)       # load_address
    struct.pack_into(">I", security, 0x178, 0x000000FF)       # região NTSC-U
    header = b"XEX2" + struct.pack(">IIII", 1, 0x3000, 0, security_offset)
    header += struct.pack(">I", len(headers))
    return header + entries + payload + bytes(security)


def _sectors(n: int) -> int:
    return max(1, (n + SECTOR - 1) // SECTOR)


def build_gdfx(tree: dict) -> bytes:
    """Imagem XISO (partição no offset 0) a partir de {nome: bytes | dict}.

    Cada tabela de diretório é uma lista encadeada pela direita (árvore
    degenerada), o que o leitor do SDK percorre igual a uma árvore balanceada.
    """
    image = bytearray(SECTOR * 33)  # setores 0..32; o 32 é o descritor de volume
    next_sector = 33

    def alloc(data: bytes) -> int:
        nonlocal next_sector
        sector = next_sector
        need = _sectors(len(data))
        end = (sector + need) * SECTOR
        if len(image) < end:
            image.extend(b"\0" * (end - len(image)))
        image[sector * SECTOR: sector * SECTOR + len(data)] = data
        next_sector += need
        return sector

    def write_dir(node: dict) -> tuple[int, int]:
        # Reserva a tabela antes dos filhos para ela ter setor conhecido.
        items = sorted(node.items(), key=lambda kv: kv[0].upper())
        sizes = []
        for name, _ in items:
            raw = 14 + len(name.encode("ascii"))
            sizes.append((raw + 3) & ~3)
        table_len = sum(sizes)
        table_sector = alloc(b"\0" * table_len)
        table = bytearray(table_len)
        offset = 0
        for i, ((name, value), size) in enumerate(zip(items, sizes)):
            if isinstance(value, dict):
                sector, length = write_dir(value)
                attrs = ATTR_DIRECTORY
            else:
                sector, length = alloc(value), len(value)
                attrs = ATTR_NORMAL
            right = (offset + size) // 4 if i + 1 < len(items) else 0
            nb = name.encode("ascii")
            struct.pack_into("<HHIIBB", table, offset, 0, right, sector, length, attrs, len(nb))
            table[offset + 14: offset + 14 + len(nb)] = nb
            # Resto da entrada fica 0xFF, como nos discos (padding).
            for j in range(offset + 14 + len(nb), offset + size):
                table[j] = 0xFF
            offset += size
        image[table_sector * SECTOR: table_sector * SECTOR + table_len] = table
        return table_sector, table_len

    root_sector, root_len = write_dir(tree)
    vol = 32 * SECTOR
    image[vol: vol + 20] = ig.GDFX_MAGIC
    struct.pack_into("<II", image, vol + 20, root_sector, root_len)
    image[vol + 0x7EC: vol + 0x7EC + 20] = ig.GDFX_MAGIC
    return bytes(image)


def sample_tree(title_id: int) -> dict:
    return {
        "default.xex": build_xex(title_id=title_id),
        "media": {"readme.txt": b"arquivo sintetico de teste\n", "big.bin": bytes(range(256)) * 20},
    }


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("out", type=Path)
    ap.add_argument("--title-id", default="415608AD", help="Title ID do XEX sintético (hex)")
    args = ap.parse_args()
    args.out.write_bytes(build_gdfx(sample_tree(int(args.title_id, 16))))
    print(args.out)
    return 0


if __name__ == "__main__":
    sys.exit(main())
