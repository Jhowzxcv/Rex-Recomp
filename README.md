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
> `game/README.md`); a recompilação acontece na sua máquina.

## Estado

O jogo recompilado roda nativo (Debug, RelWithDebInfo e Release): boot, vídeos,
menus, saves, conquistas e áudio. Todas as missões abrem e rodam sem crash nos testes
(ver `docs/TEST_REPORT.md`). Jogar a campanha do começo ao fim ainda está em playtest
(`docs/PLAYTEST.md`, `docs/GAME_COMPATIBILITY.md`).

## Instalação rápida

1. Clone com o SDK:
   `git clone --recurse-submodules https://github.com/Jhowzxcv/Rex-Recomp`
2. Coloque a **sua** cópia do jogo em `game/` — a imagem do disco (`.iso`) ou a
   pasta do jogo com o `default.xex` (ver `game/README.md`).
3. Abra a pasta `setup/` e dê dois cliques em **`setup.bat`**.

O setup instala o que faltar (perguntando antes), compila tudo na sua máquina e
cria o atalho **Rex-Recomp** na área de trabalho, que abre a tela de
configurações e o jogo. Na máquina de teste (Ryzen 5 7600, Visual Studio já instalado) o setup levou
12 minutos, mais 2 do clone; instalar o Visual Studio Build Tools soma o tempo
do download. Uma barra na janela mostra o progresso. Se algo falhar,
corrija e rode de novo — as etapas prontas são puladas.

**Windows 11:** com o *Controle Inteligente de Aplicativos* ligado, o Windows recusa os
programas compilados no seu PC e o recomp não roda; o setup avisa antes de começar.
Esse e outros casos (antivírus, ZIP do GitHub) estão em
[docs/INSTALL.md — Problemas comuns](docs/INSTALL.md#problemas-comuns).

Passo a passo manual, requisitos e diagnóstico: **[docs/INSTALL.md](docs/INSTALL.md)**.

## Requisitos

Windows 10/11 x64, placa de vídeo com Direct3D 12 e ~40 GB livres. O setup
instala Git, Python 3.13, PowerShell 7 (pelo winget), o Visual Studio 2026
Build Tools (instalador oficial da Microsoft) e CMake/Ninja portáteis.

## Licença

Código próprio deste repositório: a definir pelo proprietário. O ReXGlue SDK é
BSD-3-Clause (com partes derivadas do Xenia, BSD-3-Clause). Os assets e o
executável do jogo pertencem aos seus detentores e nunca são distribuídos aqui.
