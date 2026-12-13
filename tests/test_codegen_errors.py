"""Testes do scripts/codegen_errors.py com logs sintéticos no formato do SDK.

O formato segue third_party/rexglue-sdk/src/codegen/analyze.cpp (PrintReport) e
phase_validate.cpp; o prefixo de linha imita o padrão do logger
("%Y-%m-%d %H:%M:%S.%e %Q %-10n %j %v"). Endereços são inventados.
"""
from __future__ import annotations

import importlib.util
import sys
import tempfile
import tomllib
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("codegen_errors", ROOT / "scripts" / "codegen_errors.py")
ce = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = ce  # dataclasses com anotações adiadas procuram o módulo em sys.modules
spec.loader.exec_module(ce)

P = "2026-12-13 10:00:00.000 E codegen    1234 "
LOG = "\n".join([
    "2026-12-13 10:00:00.000 I codegen    1234 Analyze: start",
    P + "Analyze: found 5 errors",
    P + "=== ANALYSIS ERRORS ===",
    P + "Millicode (1):",
    P + "  0x8200A000: branch into millicode run off its entries",
    P + "UnresolvedCall (4):",
    P + "  0x82001234 from 0x82000F00: bl 0x82001234 from 0x82000F00 has a target in no function",
    P + "  0x82001234 from 0x82000F40: bl 0x82001234 from 0x82000F40 has a target in no function",
    P + "  0x82005678 from 0x82000100: b 0x82005678 from 0x82000100 has a target in no function",
    P + "  0x82009990 from 0x82000200: bl 0x82009990 from 0x82000200 in sub_82000180 has no CallEdge",
    P + "Total: 5 errors",
    P + "Failed: Validation failed: 4 unresolved calls, 1 millicode errors (after 4.2s)",
])


class CodegenErrorsTest(unittest.TestCase):
    def test_parse(self):
        rep = ce.parse_log(LOG)
        self.assertEqual(rep.total, 5)
        self.assertEqual(rep.declared_counts, {"Millicode": 1, "UnresolvedCall": 4})
        self.assertEqual(len(rep.entries), 5)
        self.assertEqual(rep.validation_failed, (4, 1))
        self.assertEqual(rep.bl_targets(), {0x82001234: [0x82000F00, 0x82000F40]})
        kinds = sorted((e.category, e.kind, e.reason) for e in rep.review())
        self.assertEqual(kinds, [
            ("Millicode", None, None),
            ("UnresolvedCall", "b", "has a target in no function"),
            ("UnresolvedCall", "bl", "has no CallEdge"),
        ])

    def test_last_report_wins(self):
        rep = ce.parse_log(LOG + "\n" + "\n".join([
            P + "=== ANALYSIS ERRORS ===",
            P + "UnresolvedCall (1):",
            P + "  0x82007000 from 0x82000010: bl 0x82007000 from 0x82000010 has a target in no function",
            P + "Total: 1 errors",
        ]))
        self.assertEqual(list(rep.bl_targets()), [0x82007000])

    def test_clean_log(self):
        rep = ce.parse_log("I codegen Codegen summary: 12 written, 3 unchanged, 0 deleted, 0 module(s) up to date")
        self.assertEqual(rep.entries, [])
        self.assertIsNone(rep.validation_failed)

    def test_apply_is_idempotent_and_valid_toml(self):
        with tempfile.TemporaryDirectory() as d:
            log = Path(d) / "codegen.log"
            log.write_text(LOG, encoding="utf-8")
            funcs = Path(d) / "config" / "functions.toml"
            code = ce.main([str(log), "--functions", str(funcs), "--apply"])
            self.assertEqual(code, 3)
            data = tomllib.loads(funcs.read_text(encoding="utf-8"))
            self.assertEqual(list(data["functions"]), ["0x82001234"])
            self.assertEqual(data["functions"]["0x82001234"], {})
            before = funcs.read_text(encoding="utf-8")
            ce.main([str(log), "--functions", str(funcs), "--apply"])
            self.assertEqual(funcs.read_text(encoding="utf-8"), before)

    def test_ghidra_resolves_b_targets(self):
        with tempfile.TemporaryDirectory() as d:
            csv_path = Path(d) / "functions.csv"
            csv_path.write_text(
                "entry,min,max,bytes,name,thunk\n"
                "0x82005600,0x82005600,0x820056FF,256,FUN_82005600,false\n"
                "0x82005640,0x82005640,0x8200567F,64,inner,false\n"   # aninhada: a menor vence
                "0x82009000,0x82009000,0x8200900F,16,FUN_82009000,false\n",
                encoding="utf-8")
            idx = ce.GhidraIndex.load(csv_path)
            self.assertEqual(idx.containing(0x82005678).name, "inner")
            self.assertEqual(idx.containing(0x82005610).entry, 0x82005600)
            self.assertIsNone(idx.containing(0x82008000))

            rep = ce.parse_log(LOG)
            cands = ce.ghidra_candidates(rep.review(), idx)
            self.assertEqual(cands, [{"target": 0x82005678, "site": 0x82000100,
                                      "entry": 0x82005640, "name": "inner"}])

            log = Path(d) / "codegen.log"
            log.write_text(LOG, encoding="utf-8")
            funcs = Path(d) / "functions.toml"
            ce.main([str(log), "--functions", str(funcs), "--ghidra-functions", str(csv_path)])
            self.assertFalse(funcs.exists())  # sem --apply-ghidra nada é escrito
            ce.main([str(log), "--functions", str(funcs), "--ghidra-functions", str(csv_path),
                     "--apply-ghidra"])
            data = tomllib.loads(funcs.read_text(encoding="utf-8"))
            self.assertEqual(list(data["functions"]), ["0x82005640"])

    def test_existing_hex_without_prefix_counts(self):
        with tempfile.TemporaryDirectory() as d:
            funcs = Path(d) / "functions.toml"
            funcs.write_text("[functions]\n82001234 = { name = \"Ja\" }\n", encoding="utf-8")
            self.assertEqual(ce.declared_functions(funcs), {0x82001234})
            self.assertEqual(ce.apply_bl_targets(funcs, {0x82001234: [1]}, "x"), [])


if __name__ == "__main__":
    unittest.main()
