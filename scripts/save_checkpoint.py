# Rex-Recomp — autor: Jhowzxcv (https://github.com/Jhowzxcv)
"""Mostra ou troca o checkpoint de um save, para testar o meio das missões.

O save do jogo é um XML. Ele guarda a missão aberta e, enquanto ela dura, o número do
checkpoint (docs/REVERSE_ENGINEERING.md § Save). "Continue" abre a missão nesse ponto.

    py -3.13 -I scripts/save_checkpoint.py saves/teste
    py -3.13 -I scripts/save_checkpoint.py saves/teste --set 5 --out saves/teste-cp5

O save de origem nunca muda: --set grava numa pasta nova.
"""
import argparse
import re
import shutil
import sys
from pathlib import Path

CONTENT = Path("415608AD/00000001/GREX/CONTENT.XML")
# Número da missão no save -> nome usado em GENREX_MISSION.
MISSIONS = {0: "level_1", 1: "level_2", 2: "level_3", 3: "level_4", 4: "level_5", 5: "level_7", 6: "level_8",
            7: "action_1", 8: "action_2", 9: "action_3"}
# A chave do checkpoint muda de missão para missão, mas é o único inteiro deste bloco.
CHECKPOINT = re.compile(rb"(<_1386402837>(?:(?!</_1386402837>).)*?<S32>\s*<(_\d+)>)(-?\d+)(</\2>\s*</S32>)", re.S)
MISSION = re.compile(rb"<_2570647147>(?:(?!</_2570647147>).)*?<_1203224168>(\d+)<", re.S)


def find_content(save: Path) -> Path:
    """O CONTENT.XML do save, que fica dentro da pasta do perfil."""
    found = sorted(p for p in (d / CONTENT for d in save.iterdir() if d.is_dir()) if p.is_file())
    if len(found) != 1:
        raise ValueError(f"esperava um save em {save}, achei {len(found)}")
    return found[0]


def read_state(data: bytes) -> tuple[int | None, int | None]:
    """(missão, checkpoint); None no que o save não tiver."""
    mission = MISSION.search(data)
    checkpoint = CHECKPOINT.search(data)
    return (int(mission[1]) if mission else None, int(checkpoint[3]) if checkpoint else None)


def set_checkpoint(data: bytes, checkpoint: int) -> bytes:
    """Troca o checkpoint sem mudar o tamanho do arquivo (o fim é preenchido com zeros)."""
    text, separator, padding = data.partition(b"\0")
    changed, count = CHECKPOINT.subn(lambda m: m[1] + str(checkpoint).encode() + m[4], text, count=1)
    if not count:
        raise ValueError("o save não tem checkpoint de missão")
    if len(changed) >= len(data):
        raise ValueError("o save não tem espaço para o novo valor")
    return changed.ljust(len(data), b"\0")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("save", type=Path)
    parser.add_argument("--set", type=int, metavar="N")
    parser.add_argument("--out", type=Path)
    args = parser.parse_args()
    if (args.set is None) != (args.out is None):
        parser.error("--set e --out andam juntos")
    try:
        content = find_content(args.save)
        data = content.read_bytes()
        if args.set is not None:
            changed = set_checkpoint(data, args.set)
            shutil.copytree(args.save, args.out)
            (args.out / content.relative_to(args.save)).write_bytes(changed)
            data = changed
    except (OSError, ValueError) as error:
        print(f"erro: {error}", file=sys.stderr)
        return 1
    mission, checkpoint = read_state(data)
    print(f"missão {MISSIONS.get(mission, mission)}, checkpoint {checkpoint}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
