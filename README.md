# Rex-Recomp

Port nativo para Windows x86-64 de *Generator Rex: Agent of Providence*
(Xbox 360, 2011) por recompilação estática do executável original sobre o
[ReXGlue SDK](https://github.com/rexglue/rexglue-sdk).

Autor: **Jhowzxcv** ([github.com/Jhowzxcv](https://github.com/Jhowzxcv)).

> **Projeto não oficial**, feito por fã, sem afiliação com Cartoon Network,
> Activision ou Virtuos. *Generator Rex* e as demais marcas pertencem aos seus
> donos. Este repositório **não contém** nada do jogo — nem a imagem do disco,
> nem os arquivos, nem o código gerado a partir do executável. Para usar o port
> você precisa da sua própria cópia de varejo de Xbox 360 (ver
> `assets/README.md`); a recompilação acontece na sua máquina.

## Estado

O jogo recompilado roda nativo (Debug, RelWithDebInfo e Release): boot, vídeos,
menus, gameplay da primeira fase, saves, conquistas e áudio, sem crash nos testes
(ver `docs/TEST_REPORT.md`). A campanha completa ainda está em playtest
(`docs/PLAYTEST.md`, `docs/GAME_COMPATIBILITY.md`).

Instalação, build e como jogar: **[docs/INSTALL.md](docs/INSTALL.md)**.

## Requisitos (Windows)

| Item | Versão | Como instalar |
|---|---|---|
| Visual Studio 2026 Build Tools (MSVC, Windows SDK 26100, Clang) | 18.x | `scripts/install-vs-buildtools.ps1` |
| Clang | ≥ 22 | do VS 2026, ou LLVM oficial portátil |
| CMake | 4.5.1 | `scripts/setup-toolchain.ps1` (portátil em `tools/`) |
| Ninja | 1.13.2 | idem |
| Python | 3.13 (`py -3.13`) | já instalado |
| ReXGlue SDK | v0.14.0 | submódulo `third_party/rexglue-sdk` |

```powershell
git submodule update --init --recursive
pwsh scripts/setup-toolchain.ps1
pwsh scripts/check-env.ps1
```

## Licença

Código próprio deste repositório: a definir pelo proprietário. O ReXGlue SDK é
BSD-3-Clause (com partes derivadas do Xenia, BSD-3-Clause). Os assets e o
executável do jogo pertencem aos seus detentores e nunca são distribuídos aqui.
