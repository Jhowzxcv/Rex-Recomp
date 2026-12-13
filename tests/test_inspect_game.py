"""Testes do scripts/inspect_game.py com um XEX2 sintético (sem material do jogo).

Rodar: py -3.13 -I -m unittest discover -s tests -v   (a partir da raiz do repo)
"""
from __future__ import annotations

import importlib.util
import struct
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("inspect_game", ROOT / "scripts" / "inspect_game.py")
ig = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ig)
sys.path.insert(0, str(Path(__file__).resolve().parent))


from synthetic import build_gdfx, build_xex, sample_tree  # noqa: E402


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

    def test_import_string_table_bounded(self):
        """strtab_size absurdo não faz o parser andar além do cabeçalho (revisão do Codex)."""
        data = bytearray(build_xex())
        names_at = data.find(b"xboxkrnl.exe\0")
        self.assertGreater(names_at, 8)
        struct.pack_into(">I", data, names_at - 8, 0xFFFFFFFF)
        with tempfile.TemporaryDirectory() as d:
            p = Path(d) / "default.xex"
            p.write_bytes(bytes(data))
            info = ig.parse_xex(p)  # antes: laço de ~4 bilhões de iterações
        self.assertIn("import_libraries", info)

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

    def test_synthetic_gdfx_layout(self):
        """A ISO sintética tem o descritor no setor 32 e a árvore esperada."""
        tree = sample_tree(0x415608AD)
        img = build_gdfx(tree)
        with tempfile.TemporaryDirectory() as d:
            p = Path(d) / "s.iso"
            p.write_bytes(img)
            r = ig.probe_disc_image(p)
        self.assertEqual(r["gdfx"]["partition_offset"], "0x00000000")

        def walk(sector: int, length: int) -> dict:
            out, base, off = {}, sector * 2048, 0
            while off < length:
                left, right, sec, size, attrs, nlen = struct.unpack_from("<HHIIBB", img, base + off)
                self.assertEqual(left, 0)
                name = img[base + off + 14: base + off + 14 + nlen].decode("ascii")
                out[name] = walk(sec, size) if attrs & 0x10 else img[sec * 2048: sec * 2048 + size]
                if not right:
                    break
                off = right * 4
            return out

        root_sector, root_len = struct.unpack_from("<II", img, 32 * 2048 + 20)
        self.assertEqual(walk(root_sector, root_len), tree)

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
