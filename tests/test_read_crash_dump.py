"""Testes do scripts/read_crash_dump.py com um minidump sintético."""
import contextlib
import importlib.util
import io
import struct
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))
spec = importlib.util.spec_from_file_location("read_crash_dump", ROOT / "scripts" / "read_crash_dump.py")
rcd = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = rcd
spec.loader.exec_module(rcd)

BASE = 0x7FF600000000      # onde o "genrex.exe" está carregado
TEXT_RVA, RDATA_RVA, IMAGE_SIZE = 0x1000, 0x20000, 0x40000
COUNT = 1100
GUEST_BASE = 0x100000000
STACK = 0x80F0000000
TID_MAIN, TID_FAULT = 100, 200


def mapped_image():
    """Imagem carregada: cabeçalho PE, .text com calls e .rdata com a tabela."""
    img = bytearray(IMAGE_SIZE)
    struct.pack_into("<I", img, 0x3C, 0x80)
    img[0x80:0x84] = b"PE\0\0"
    opt_size = 0xF0
    struct.pack_into("<HHIIIHH", img, 0x84, 0x8664, 2, 0, 0, 0, opt_size, 0x22)
    struct.pack_into("<H", img, 0x98, 0x20B)
    struct.pack_into("<Q", img, 0x98 + 24, 0x140000000)  # base preferida (não usada)
    sec = 0x98 + opt_size
    struct.pack_into("<8sIIII", img, sec, b".text", RDATA_RVA - TEXT_RVA, TEXT_RVA, 0, 0)
    struct.pack_into("<8sIIII", img, sec + 40, b".rdata", IMAGE_SIZE - RDATA_RVA, RDATA_RVA, 0, 0)
    # guest 0x82250000 + 0x40*i -> host TEXT_RVA + 0x20*i (ponteiros relocados para BASE)
    for i in range(COUNT):
        struct.pack_into("<IIQ", img, RDATA_RVA + 16 * i, 0x82250000 + 0x40 * i, 0, BASE + TEXT_RVA + 0x20 * i)
    # sub_82250040 (+0x20): call rel32 terminando em +0x30
    img[TEXT_RVA + 0x2B] = 0xE8
    # sub_82250080 (+0x40): call rax (FF D0) terminando em +0x50
    img[TEXT_RVA + 0x4E:TEXT_RVA + 0x50] = b"\xFF\xD0"
    # sub_822500C0 (+0x60): sem call antes de +0x70 (valor solto na pilha)
    return bytes(img)


def context(rip, rsp):
    ctx = bytearray(0x4D0)
    struct.pack_into("<Q", ctx, 0x98, rsp)
    struct.pack_into("<Q", ctx, 0xF8, rip)
    return bytes(ctx)


def build_dump(list32=False):
    image = mapped_image()
    stack = bytearray(0x1000)
    struct.pack_into("<Q", stack, 0x08, BASE + TEXT_RVA + 0x30)   # retorno válido (E8)
    struct.pack_into("<Q", stack, 0x18, BASE + TEXT_RVA + 0x70)   # não é retorno
    struct.pack_into("<Q", stack, 0x20, BASE + TEXT_RVA + 0x50)   # retorno válido (FF D0)
    guest_page = bytes(range(16)) * 4
    phys = bytes(range(0x80, 0x90))  # RAM física +0x1000 = guest 0xE0000000
    regions = [(BASE, image), (STACK, bytes(stack)), (GUEST_BASE + 0x4005E960, guest_page),
               (GUEST_BASE + rcd.PHYSICAL_OFFSET + 0x1000, phys)]

    name = "C:\\x\\genrex.exe".encode("utf-16-le")
    blobs = bytearray()
    out = bytearray(32)  # cabeçalho preenchido no fim
    streams = []

    def add(data):
        off = len(out)
        out.extend(data)
        return off

    name_rva = add(struct.pack("<I", len(name)) + name)
    ctx_main = add(context(BASE + TEXT_RVA + 0x10, STACK))
    ctx_fault = add(context(BASE + TEXT_RVA + 0x90, STACK))
    mod = struct.pack("<QIIII", BASE, IMAGE_SIZE, 0, 0, name_rva) + b"\0" * (108 - 24)
    streams.append((rcd.MODULE_LIST, add(struct.pack("<I", 1) + mod), 4 + 108))
    thread = lambda tid, ctx: struct.pack("<IIIIQQIIII", tid, 0, 0, 0, 0, STACK, len(stack), 0, 0x4D0, ctx)
    tl = struct.pack("<I", 2) + thread(TID_MAIN, ctx_main) + thread(TID_FAULT, ctx_fault)
    streams.append((rcd.THREAD_LIST, add(tl), len(tl)))
    exc = struct.pack("<II", TID_FAULT, 0) + struct.pack("<IIQQII", 0xC0000005, 0, 0, BASE + TEXT_RVA + 0x90, 2, 0)
    exc += struct.pack("<15Q", 0, GUEST_BASE, *([0] * 13)) + struct.pack("<II", 0x4D0, ctx_fault)
    streams.append((rcd.EXCEPTION, add(exc), len(exc)))
    mem_list_off = len(out)
    if list32:  # dump seletivo: MINIDUMP_MEMORY_LIST {u32 n, {u64 início, u32 tamanho, u32 rva}}
        mem_list_size = 4 + 16 * len(regions)
        out.extend(b"\0" * mem_list_size)
        streams.append((rcd.MEMORY_LIST, mem_list_off, mem_list_size))
    else:
        mem_list_size = 16 + 16 * len(regions)
        out.extend(b"\0" * mem_list_size)
        streams.append((rcd.MEMORY64_LIST, mem_list_off, mem_list_size))
    dir_rva = add(b"\0" * (12 * len(streams)))
    base_rva = len(out)
    if list32:
        struct.pack_into("<I", out, mem_list_off, len(regions))
    else:
        struct.pack_into("<QQ", out, mem_list_off, len(regions), base_rva)
    for i, (start, data) in enumerate(regions):
        if list32:
            struct.pack_into("<QII", out, mem_list_off + 4 + 16 * i, start, len(data), len(out))
        else:
            struct.pack_into("<QQ", out, mem_list_off + 16 + 16 * i, start, len(data))
        out.extend(data)
    for i, (kind, rva, size) in enumerate(streams):
        struct.pack_into("<III", out, dir_rva + 12 * i, kind, size, rva)
    struct.pack_into("<4sIIII", out, 0, b"MDMP", 0xA793, len(streams), dir_rva, 0)
    return bytes(out)


class ReadCrashDumpTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.path = Path(self.tmp.name) / "genrex_crash_20261214-010000.dmp"
        self.path.write_bytes(build_dump())

    def tearDown(self):
        self.tmp.cleanup()

    def run_main(self, *extra):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            self.assertEqual(rcd.main([str(self.path), *extra]), 0)
        return out.getvalue()

    def test_call_before(self):
        self.assertTrue(rcd.call_before(b"\0\0\xE8\0\0\0\0"))          # call rel32
        self.assertTrue(rcd.call_before(b"\0\0\0\0\0\xFF\xD0"))        # call rax
        self.assertTrue(rcd.call_before(b"\0\xFF\x15\0\0\0\0"))        # call [rip+disp32]
        self.assertTrue(rcd.call_before(b"\0\0\0\0\xFF\x50\x08"))      # call [rax+8]
        self.assertFalse(rcd.call_before(b"\0\0\0\0\0\xFF\xE0"))       # jmp rax
        self.assertFalse(rcd.call_before(b"\x90" * 7))

    def test_fault_thread_and_frames(self):
        text = self.run_main()
        self.assertIn(f"{COUNT} funções do jogo mapeadas", text)
        self.assertIn("ACCESS_VIOLATION", text)
        self.assertIn("leitura de 0x100000000 (guest 00000000)", text)
        fault = text.index(f"== thread {TID_FAULT}")
        self.assertLess(fault, text.index(f"== thread {TID_MAIN}"))  # a da falha vem primeiro
        block = text[fault:text.index(f"== thread {TID_MAIN}")]
        self.assertIn("<== FALHA", block)
        self.assertIn("agora: sub_82250100 +0x10", block)            # rip em TEXT+0x90
        self.assertIn("sub_82250040 +0x10", block)                   # retorno do E8
        self.assertIn("sub_82250080 +0x10", block)                   # retorno do FF D0
        self.assertNotIn("sub_822500C0", block)                      # sem call antes

    def test_guest_hexdump(self):
        text = self.run_main("--guest", "0x4005E960:0x20")
        self.assertIn("4005E960  00010203 04050607 08090A0B 0C0D0E0F", text)
        text = self.run_main("--guest", "0x10:4")
        self.assertIn("fora do dump", text)

    def test_selective_dump_and_physical_window(self):
        self.path.write_bytes(build_dump(list32=True))
        text = self.run_main("--guest", "0xE0000000:0x10", "--guest", "0x4005E960:0x10")
        self.assertIn("sub_82250040 +0x10", text)
        self.assertIn("E0000000  80818283 84858687 88898A8B 8C8D8E8F", text)
        self.assertIn("4005E960  00010203 04050607 08090A0B 0C0D0E0F", text)

    def test_rejects_non_dump(self):
        self.path.write_bytes(b"\0" * 64)
        with self.assertRaises(ValueError):
            rcd.Dump(self.path)


if __name__ == "__main__":
    unittest.main()
