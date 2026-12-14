"""Testes do scripts/symbolize_crash.py com um PE32+ sintético."""
import contextlib
import importlib.util
import io
import struct
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location("symbolize_crash", ROOT / "scripts" / "symbolize_crash.py")
sym = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = sym
spec.loader.exec_module(sym)

IMAGE_BASE = 0x140000000
TEXT_RVA = 0x1000
RDATA_RVA = 0x200000
FILE_ALIGN = 0x200
COUNT = 1200  # a busca exige pelo menos 1000 entradas


def build_pe(entries):
    """PE32+ mínimo: .text vazio e .rdata com a tabela {u32 guest, u32 0, u64 host}."""
    table = b"".join(struct.pack("<IIQ", g, 0, IMAGE_BASE + rva) for g, rva in entries)
    rdata = b"\xAA" * 24 + table + b"\0" * 8  # lixo antes da tabela
    headers = bytearray(0x400)
    struct.pack_into("<I", headers, 0x3C, 0x80)
    headers[0x80:0x84] = b"PE\0\0"
    opt_size = 0xF0
    struct.pack_into("<HHIIIHH", headers, 0x84, 0x8664, 2, 0, 0, 0, opt_size, 0x22)
    opt = 0x98
    struct.pack_into("<H", headers, opt, 0x20B)
    struct.pack_into("<Q", headers, opt + 24, IMAGE_BASE)
    sec = opt + opt_size
    text_size = RDATA_RVA - TEXT_RVA
    rdata_raw = (len(rdata) + FILE_ALIGN - 1) // FILE_ALIGN * FILE_ALIGN
    struct.pack_into("<8sIIII", headers, sec, b".text", text_size, TEXT_RVA, 0, 0x400)
    struct.pack_into("<8sIIII", headers, sec + 40, b".rdata", len(rdata), RDATA_RVA, rdata_raw, 0x400)
    return bytes(headers) + rdata.ljust(rdata_raw, b"\0")


class SymbolizeCrashTest(unittest.TestCase):
    def setUp(self):
        # funções guest a cada 0x40, código host a cada 0x100, em ordem embaralhada
        self.entries = [(0x82250000 + 0x40 * i, TEXT_RVA + 0x100 * ((i * 7) % COUNT)) for i in range(COUNT)]
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name)
        self.exe = self.dir / "genrex.exe"
        self.exe.write_bytes(build_pe(self.entries))

    def tearDown(self):
        self.tmp.cleanup()

    def test_finds_table(self):
        data = self.exe.read_bytes()
        base, secs = sym.read_sections(data)
        self.assertEqual(base, IMAGE_BASE)
        size = max(va + vs for _, va, vs, _, _ in secs)
        table = sym.find_table(data, base, secs, size)
        self.assertEqual(len(table), COUNT)
        self.assertIn((TEXT_RVA, 0x82250000), table)

    def test_symbolizes_crash_lines(self):
        guest, rva = self.entries[5]
        log = self.dir / "genrex_001.log"
        log.write_text(
            "2026-12-13 22:42:45.453 I system     t1 genrex.exe+0x00001000 (não é crash)\n"
            f"2026-12-13 22:42:45.453 C system     t36096     [ 9] 0x00007ff6 (genrex.exe+0x{rva + 0x41:08x})\n",
            encoding="utf-8",
        )
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            self.assertEqual(sym.main(["symbolize_crash.py", str(self.exe), str(log)]), 0)
        lines = [l for l in out.getvalue().splitlines() if "->" in l]
        self.assertEqual(len(lines), 1, out.getvalue())
        self.assertIn(f"sub_{guest:08X} +0x41", lines[0])

    def test_rejects_non_pe(self):
        bad = self.dir / "x.exe"
        bad.write_bytes(b"\0" * 0x200)
        with self.assertRaises(ValueError):
            sym.read_sections(bad.read_bytes())


if __name__ == "__main__":
    unittest.main()
