"""Testes do scripts/import_status.py com um log e um SDK sintéticos."""
import importlib.util
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location("import_status", ROOT / "scripts" / "import_status.py")
ist = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = ist
spec.loader.exec_module(ist)

LOG = """i> 00001 Loading module GAME:\\default.xex
    xam.xex - 6 imports
    xboxkrnl.exe - 8 imports
 xam - 3 imports
   Version: 0.0.20764.32
   F 82000600 8317712C 2DC ( 732)    XamShowMessageBoxUIEx
   F 82000604 8317713C 3CD ( 973)    XGetLanguage
   F 82000614 831782CC 04D (  77) !! NetDll_XNetQosGetListenStats
 xboxkrnl - 4 imports
   F 82000700 83178000 0B4 ( 180)    KfReleaseSpinLock
   F 82000704 83178010 1A5 ( 421) !! __C_specific_handler
   V 82000820          158 ( 344)    XboxKrnlVersion
   V 82000A54          059 (  89)    KeDebugMonitorData
"""

FILES = {
    "src/xam/xam_info.cpp": """
u32 XGetLanguage_entry() { return 1; }
REX_XAM_BODY(__imp__XGetLanguage, rex::xam::XGetLanguage_entry)
""",
    "src/kernel/xam/xam_forwards.cpp": "REX_XAM_FORWARD(__imp__XGetLanguage)\nREX_XAM_FORWARD(__imp__XamShowMessageBoxUIEx)\n",
    "src/kernel/xam/xam_stub.cpp": "REX_EXPORT_STUB(__imp__NetDll_XNetQosGetListenStats);\n",
    "src/kernel/xboxkrnl/xboxkrnl_threading.cpp": """
void KfReleaseSpinLock_entry(MappedU32 lock_ptr, u32 old_irql) {
  // libera
  *lock_ptr = 0;
}
REX_EXPORT_NO_STOP_CHECK(__imp__KfReleaseSpinLock, rex::kernel::xboxkrnl::KfReleaseSpinLock_entry)
""",
    "src/kernel/xboxkrnl/xboxkrnl_rtl.cpp": """
void __C_specific_handler_entry() {
  // comentário antes do stub: com o regex antigo o corpo virava vazio (revisão do Codex)
  REX_KERNEL_STUB("__C_specific_handler");
}
REX_EXPORT(__imp____C_specific_handler, rex::kernel::xboxkrnl::__C_specific_handler_entry)
""",
    "src/kernel/xboxkrnl/xboxkrnl_module.cpp": "  SetVariable(0x0158, version_ptr);\n",
}


class ImportStatusTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name)
        self.sdk = self.dir / "sdk"
        for rel, text in FILES.items():
            p = self.sdk / rel
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_text(text, encoding="utf-8")
        self.log = self.dir / "xenia.log"
        self.log.write_text(LOG, encoding="utf-8")

    def tearDown(self):
        self.tmp.cleanup()

    def test_parse_modules_and_variables(self):
        imps = ist.parse_imports(self.log)
        self.assertEqual(len(imps), 7)
        self.assertEqual({i["module"] for i in imps[:3]}, {"xam.xex"})
        self.assertEqual({i["module"] for i in imps[3:]}, {"xboxkrnl.exe"})
        var = [i for i in imps if i["kind"] == "V"]
        self.assertEqual([(i["name"], i["ordinal"]) for i in var], [("XboxKrnlVersion", 0x158), ("KeDebugMonitorData", 0x59)])
        self.assertEqual([i["name"] for i in imps if i["xenia"] == "não implementado"],
                         ["NetDll_XNetQosGetListenStats", "__C_specific_handler"])

    def test_classification(self):
        out = self.dir / "out.json"
        self.assertEqual(ist.main([str(self.log), "--sdk", str(self.sdk), "--json", str(out)]), 0)
        import json
        got = {i["name"]: i["sdk"] for i in json.loads(out.read_text(encoding="utf-8"))}
        self.assertEqual(got, {
            "XamShowMessageBoxUIEx": "encaminhado sem corpo",
            "XGetLanguage": "implementado",
            "NetDll_XNetQosGetListenStats": "stub",
            "KfReleaseSpinLock": "implementado",
            "__C_specific_handler": "stub (só log)",
            "XboxKrnlVersion": "implementado",
            "KeDebugMonitorData": "variável não preenchida",
        })

    def test_empty_log_fails(self):
        empty = self.dir / "vazio.log"
        empty.write_text("nada\n", encoding="utf-8")
        self.assertEqual(ist.main([str(empty), "--sdk", str(self.sdk)]), 1)


if __name__ == "__main__":
    unittest.main()
