"""Testes do scripts/inspect_game.py com um XEX2 sintético (sem material do jogo).

Rodar: py -3.13 -I -m unittest discover -s tests -v   (a partir da raiz do repo)
"""
from __future__ import annotations

import importlib.util
import struct
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("inspect_game", ROOT / "scripts" / "inspect_game.py")
ig = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ig)


def build_xex() -> bytes:
    """Monta um XEX2 mínimo com os cabeçalhos que o script lê."""
    headers = []  # (key, value_or_offset, payload | None)

    exec_info = struct.pack(">IIII", 0x1234ABCD, 0x20000500, 0x20000000, 0x41560999)
    exec_info += struct.pack(">BBBB", 0, 0, 1, 1) + struct.pack(">I", 0x41560999)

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


class InspectXexTest(unittest.TestCase):
    def test_parse_synthetic_xex(self):
        with tempfile.TemporaryDirectory() as d:
            p = Path(d) / "default.xex"
            p.write_bytes(build_xex())
            info = ig.parse_xex(p)
        self.assertEqual(info["entry_point"], "0x82123456")
        self.assertEqual(info["image_base_address"], "0x82000000")
        ex = info["execution_info"]
        self.assertEqual(ex["title_id"], "41560999")
        self.assertEqual(ex["media_id"], "1234ABCD")
        self.assertEqual(ex["version"], "2.0.5.0")
        self.assertEqual((ex["disc_number"], ex["disc_count"]), (1, 1))
        self.assertEqual(info["original_pe_name"], "GenRex.exe")
        libs = info["static_libraries"]
        self.assertEqual([l["name"] for l in libs], ["XAPILIB", "D3D9"])
        self.assertEqual(libs[0]["version"], "2.0.21256.3")
        self.assertEqual(libs[0]["approval"], "approved")
        imps = info["import_libraries"]
        self.assertEqual([i["name"] for i in imps], ["xboxkrnl.exe", "xam.xex"])
        self.assertEqual([i["import_record_count"] for i in imps], [2, 1])
        self.assertEqual(info["security_info"]["load_address"], "0x82000000")
        self.assertEqual(info["security_info"]["region"], "0x000000FF")

    def test_rejects_non_xex(self):
        with tempfile.TemporaryDirectory() as d:
            p = Path(d) / "x.xex"
            p.write_bytes(b"MZ" + b"\0" * 64)
            with self.assertRaises(ValueError):
                ig.parse_xex(p)

    def test_probe_disc_image_xgd2(self):
        with tempfile.TemporaryDirectory() as d:
            p = Path(d) / "g.iso"
            off = 0x0FD90000 + ig.GDFX_MAGIC_SECTOR_OFFSET
            with p.open("wb") as f:
                f.seek(off)
                f.write(ig.GDFX_MAGIC)
                f.write(b"\0" * 64)
            r = ig.probe_disc_image(p)
        self.assertEqual(r["gdfx"]["layout"], "XGD2")

    def test_file_hashes_known_vector(self):
        with tempfile.TemporaryDirectory() as d:
            p = Path(d) / "abc.bin"
            p.write_bytes(b"abc")
            h = ig.file_hashes(p)
        self.assertEqual(h["crc32"], "352441c2")
        self.assertEqual(h["md5"], "900150983cd24fb0d6963f7d28e17f72")
        self.assertEqual(h["sha1"], "a9993e364706816aba3e25717850c26c9cd0d89d")
        self.assertEqual(h["size"], 3)

    def test_compare_redump(self):
        ref = ig.REDUMP_REFERENCE
        same = {k: ref[k] for k in ("size", "crc32", "md5", "sha1")}
        self.assertTrue(ig.compare_redump(same)["verdict"].startswith("idêntica"))
        trimmed = dict(same, size=ref["size"] - 1, md5="0" * 32)
        self.assertIn("tamanho diferente", ig.compare_redump(trimmed)["verdict"])
        tampered = dict(same, sha1="0" * 40)
        self.assertIn("HASH DIFERENTE", ig.compare_redump(tampered)["verdict"])


if __name__ == "__main__":
    unittest.main()
