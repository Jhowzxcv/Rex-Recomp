# Generator Rex Recompiled

Port nativo para Windows x86-64 de *Generator Rex: Agent of Providence*
(Xbox 360, 2011) por recompilação estática do executável original sobre o
[ReXGlue SDK](https://github.com/rexglue/rexglue-sdk).

Autor: **Jhowzxcv** ([github.com/Jhowzxcv](https://github.com/Jhowzxcv)).

> Este repositório **não contém** nada do jogo. Para usar o port você precisa
> de uma cópia própria do disco de Xbox 360. Ver `assets/README.md`.

## Estado

Fase 3: o jogo recompilado compila e chega à tela de título. Ver `docs/PROGRESS.md` e `docs/ROADMAP.md`.

Instalação, build e como jogar: **[docs/INSTALL.md](docs/INSTALL.md)**. Para jogar já com o build pronto: `jogar.bat`.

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
