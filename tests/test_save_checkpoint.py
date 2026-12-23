"""Testes do scripts/save_checkpoint.py com um save sintético."""
import contextlib
import importlib.util
import io
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location("save_checkpoint", ROOT / "scripts" / "save_checkpoint.py")
sc = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = sc
spec.loader.exec_module(sc)

SIZE = 1024


def build(checkpoint=b"<S32><_609559832>0</_609559832></S32>", mission=1):
    """Um save com o mesmo formato do jogo: XML seguido de zeros até o tamanho fixo."""
    text = (b"<SAVEGAME_ROOT><Chunks>"
            b"<_11><S32><_22>7</_22></S32></_11>"
            b"<_1386402837>" + checkpoint + b"<F32><_46450718>100</_46450718></F32></_1386402837>"
            b"<_2570647147><S32><_962947285>-1</_962947285></S32>"
            b"<U32><_868105887>2</_868105887><_1203224168>%d</_1203224168></U32></_2570647147>"
            b"</Chunks></SAVEGAME_ROOT>") % mission
    return text.ljust(SIZE, b"\0")


class SaveCheckpointTest(unittest.TestCase):
    def test_reads_mission_and_checkpoint(self):
        self.assertEqual(sc.read_state(build()), (1, 0))

    def test_save_without_checkpoint(self):
        """No menu ou entre missões o bloco não tem o inteiro; o de outro bloco não vale."""
        data = build(checkpoint=b"")
        self.assertEqual(sc.read_state(data), (1, None))
        with self.assertRaises(ValueError):
            sc.set_checkpoint(data, 3)

    def test_set_changes_only_the_checkpoint(self):
        data = build()
        changed = sc.set_checkpoint(data, 12)
        self.assertEqual(sc.read_state(changed), (1, 12))
        self.assertEqual(len(changed), SIZE)
        self.assertEqual(changed.rstrip(b"\0"), data.rstrip(b"\0").replace(b"<_609559832>0<", b"<_609559832>12<"))

    def test_refuses_to_grow_the_file(self):
        data = build().rstrip(b"\0") + b"\0"
        with self.assertRaises(ValueError):
            sc.set_checkpoint(data, 12)

    def test_command_writes_a_copy_and_keeps_the_source(self):
        with tempfile.TemporaryDirectory() as folder:
            source, target = Path(folder) / "a", Path(folder) / "b"
            content = source / "B13EBABEBABEBABE" / sc.CONTENT
            content.parent.mkdir(parents=True)
            content.write_bytes(build())
            sys.argv = ["save_checkpoint.py", str(source), "--set", "4", "--out", str(target)]
            with contextlib.redirect_stdout(io.StringIO()) as out:
                self.assertEqual(sc.main(), 0)
            self.assertIn("checkpoint 4", out.getvalue())
            self.assertEqual(content.read_bytes(), build())
            self.assertEqual(sc.read_state(sc.find_content(target).read_bytes()), (1, 4))
            with contextlib.redirect_stderr(io.StringIO()):
                self.assertEqual(sc.main(), 1)  # a pasta de destino já existe


if __name__ == "__main__":
    unittest.main()
