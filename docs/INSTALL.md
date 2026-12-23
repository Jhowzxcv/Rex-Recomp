# Instalação e execução

Port nativo Windows x86-64 de *Generator Rex: Agent of Providence* (Xbox 360) por
recompilação estática do `default.xex` sobre o ReXGlue SDK. Autor: **Jhowzxcv**.

> O repositório não contém nada do jogo, e o executável gerado é derivado do XEX
> original: `assets/`, `generated/`, `out/` e `dist/` ficam só na sua máquina.
> Use uma cópia do seu disco de varejo (Title ID `415608AD`).

## Requisitos

| Item | Versão | Como obter |
|---|---|---|
| Windows 10/11 x64, GPU com Direct3D 12 | — | — |
| Visual Studio 2026 Build Tools (MSVC x64, Windows SDK 26100, Clang) | 18.x / Clang ≥ 22 | `scripts/install-vs-buildtools.ps1` (pede UAC e a licença) |
| CMake, Ninja (e, para desenvolver, 7-Zip, Ghidra, JDK 25), portáteis com hash conferido | fixados | `scripts/setup-toolchain.ps1` |
| Git, Python 3.13 (`py -3.13`), PowerShell 7 (`pwsh`) | — | winget (o setup oferece instalar) |
| ReXGlue SDK | v0.14.0 | submódulo: `git submodule update --init --recursive` |
| Espaço livre | ~40 GB (jogo 3,7 GB + build) | — |

`pwsh scripts/check-env.ps1` confere tudo (código 0 = pronto).

## Instalação automática

1. `git clone --recurse-submodules https://github.com/Jhowzxcv/Rex-Recomp`
2. Coloque a sua cópia do jogo em `game/`: a imagem do disco (`.iso`) ou a pasta
   do jogo com o `default.xex` (ver `game/README.md`).
3. Dois cliques em `setup/setup.bat`.

O `setup/setup.ps1` faz, em ordem, o mesmo que o passo a passo manual abaixo:
confere Git, Python 3.13 e PowerShell 7 (oferece instalar pelo winget, com a sua
confirmação), baixa o SDK, instala o Visual Studio Build Tools se faltar
(instalador oficial: aceite o UAC e a licença na tela), baixa CMake e Ninja,
compila o SDK, copia o jogo de `game/` para `assets/`, recompila e compila o
jogo, monta `dist/genrex/` e cria o atalho **Rex-Recomp** na área de trabalho.
Cada etapa pula o que já está pronto: se algo falhar, corrija e rode de novo.
O registro fica em `logs/setup/`. Opções: `-GameSource <iso ou pasta>` e
`-NoShortcut`.

## Passo a passo manual

```powershell
git clone --recurse-submodules https://github.com/Jhowzxcv/Rex-Recomp
pwsh scripts/install-vs-buildtools.ps1  # Visual Studio Build Tools (UAC + licença), se faltar
pwsh scripts/setup-toolchain.ps1 -Only cmake,ninja   # CMake e Ninja portáteis em tools/
pwsh scripts/build-sdk.ps1 -Config Release           # compila e instala o ReXGlue SDK
pwsh scripts/prepare-assets.ps1 -Source game\jogo.iso   # jogo -> assets/ (+ conquistas e ícone)
pwsh scripts/codegen.ps1                # PowerPC -> C++ (generated/), com checagem
pwsh scripts/build-game.ps1 -Config Release
pwsh scripts/package-dist.ps1 -Shortcut # dist/genrex/ + atalho "Rex-Recomp" na área de trabalho
```

`-Source` aceita a ISO ou a pasta do jogo. `pwsh scripts/check-env.ps1` confere o
ambiente (código 0 = pronto). Para desenvolver (Ghidra, JDK, as três
configurações do SDK): `pwsh scripts/setup-toolchain.ps1` e
`pwsh scripts/build-sdk.ps1` sem parâmetros. O `scripts/init-project.ps1` só foi
usado para criar o projeto; num clone, pule (ele se recusa a rodar).

O ícone do atalho e da tela de configurações sai da cópia do jogo de cada um: o
`prepare-assets` extrai as conquistas e o ícone do título do `default.xex` para
`assets/metadata/` e o `package-dist` gera `dist/genrex/icon.ico`. O repositório
não traz nenhuma imagem do jogo.

Se o pacote do jogo vier compactado de terceiros, passe-o antes por
`scripts/scan-game-archive.ps1` (Defender + estrutura + assinaturas; extrai para
`game/extracted/`).
## Problemas comuns

O registro de cada instalação fica em `logs/setup/`; os de compilação, em
`logs/build/`.

**"O Controle Inteligente de Aplicativos do Windows está ligado" ou código
`0xC0E90002` / `-1058471934`** (`STATUS_SYSTEM_INTEGRITY_POLICY_VIOLATION`).
O Controle Inteligente de Aplicativos (Smart App Control) do Windows 11 recusa
todo programa sem assinatura digital conhecida — inclusive os que o setup
compila no seu próprio PC (`rexglue.exe`, `genrex.exe`, `Rex-Recomp.exe`) — e
não aceita exceção por arquivo. Assinar não resolve: cada pessoa compila os
próprios executáveis. Para conferir (0 desligado, 1 ligado, 2 avaliação):

```powershell
Get-ItemPropertyValue 'HKLM:\SYSTEM\CurrentControlSet\Control\CI\Policy' VerifiedAndReputablePolicyState
Get-WinEvent -LogName 'Microsoft-Windows-CodeIntegrity/Operational' -MaxEvents 5 | Format-List TimeCreated, Message
```

O único caminho é desligá-lo: Segurança do Windows → Controle de aplicativos e
do navegador → Configurações do Controle Inteligente de Aplicativos →
Desativado. A decisão é sua: o Windows Defender (ou outro antivírus) continua
protegendo, mas em várias versões do Windows 11 ele só volta a ser ligado
reinstalando o Windows. O setup confere isso antes de começar e para com essa
explicação; no modo de avaliação (2) ele só avisa, porque o Windows pode ligá-lo
depois. Depois de desligar, rode o setup de novo.

**Antivírus bloqueou o `setup.ps1` (ex.: Norton "IDP.Generic").** É detecção
por comportamento, não um vírus conhecido: o setup baixa e instala programas
(winget, Visual Studio Build Tools, CMake), o que se parece com o que um
instalador malicioso faz. Não mande para a quarentena. Confira que os arquivos
são os do GitHub, sem alteração:

```powershell
git status          # "nothing to commit, working tree clean"
git log -1 --oneline
```

Se estiverem limpos, libere só esse arquivo no antivírus (exceção para o
arquivo, sem desligar a proteção), rode o setup de novo — ele continua de onde
parou — e, se quiser, reporte o falso positivo ao fabricante do antivírus.

**"Esta pasta não veio de um git clone".** O ZIP do GitHub não traz o ReXGlue
SDK, que é um submódulo. Baixe com
`git clone --recurse-submodules https://github.com/Jhowzxcv/Rex-Recomp`.

**"Nenhum jogo em game/" ou Title ID diferente.** Veja `game/README.md`: a ISO
ou a pasta com o `default.xex`, uma cópia só, nada compactado.

**Política de execução do PowerShell.** O `setup.bat` roda o setup com
`-ExecutionPolicy RemoteSigned` (só para esse processo), que basta para os
scripts de um clone; scripts baixados da internet continuam exigindo
assinatura. Rodar à mão: `pwsh -File setup\setup.ps1`.

## Atualizar

Na pasta do projeto, com o jogo fechado:

```powershell
git pull
```

e dois cliques em `setup\setup.bat` de novo. Só o que mudou é recompilado; saves e
configurações (`dist/genrex/user/`, `dist/genrex/genrex.toml`) ficam como estão. A
primeira abertura depois de uma atualização da parte gráfica recria o cache de shaders.

## Jogar

- **Atalho "Rex-Recomp" / pacote:** `dist/genrex/Rex-Recomp.exe` — tela de configurações (vídeo,
  áudio, controles, idioma) que grava o `genrex.toml` e inicia o jogo pelo botão
  JOGAR ou pelo START do controle (D-018). `dist/genrex/jogar.bat` inicia direto.
  Saves em `dist/genrex/user/`, logs em `dist/genrex/logs/`.

Controles: controle de Xbox 360/One (SDL3 + XInput, vibração). Teclado como
controle (`hid.mnk_mode`, ligado pelos lançadores do projeto; com um controle
conectado, os dois se somam): WASD analógico esquerdo, setas analógico direito,
`;`/Espaço A, `'`/Backspace B, L X, P Y, X/Enter START, Z/Tab BACK, Q/E e I/O
gatilhos, 1/3 ombros, F/K clique dos analógicos, Shift+setas direcional (teclas
padrão do SDK, mudam em F4). O mapeamento de teclado ainda não foi testado à mão
neste port — os testes automáticos usam o controle virtual.

Teclas do runtime: **F3** sobreposição de debug, **F4** configurações (resolução,
vsync, áudio, controles), **F5** contador de FPS (`genrex.show_fps`), **F7**
conquistas, **`** console.

Configurações úteis (linha de comando `--nome=valor` ou `genrex.toml`):

| Configuração | Padrão | Uso |
|---|---|---|
| `ui.fullscreen` | `true` | `false` para janela |
| `ui.resolution` | (do monitor) | `720p`, `1080p`, `1440p`, `4k` ou `LxA` |
| `gpu.vsync` | `true` | sincronia vertical |
| `gpu.resolution_scale_x` / `_y` | `1` | escala interna (2 = 2×); pode custar desempenho |
| `gpu.xenos.resolution_scale_three_quarters` | `false` | com a escala 2, `true` desenha em 1,5× (1920×1080) (D-035) |
| `gpu.xenos.scene_msaa_samples` | `4` | amostras por pixel da cena: `2` ou `1` rendem mais FPS com bordas menos lisas (D-033); em 2× ou 3× quase não se nota |
| `gpu.xenos.exact_pixel_shader_math` | `false` | `true` reproduz a aritmética do console nos shaders de pixel (D-022); bem mais lento, para tirar dúvida de imagem |
| `gpu.xenos.exact_vertex_shader_math` | `false` | `true` faz o mesmo nos shaders de vértice (D-029); mais lento, para tirar dúvida de imagem |
| `gpu.xenos.skip_overwritten_edram_transfers` | `true` | `false` volta a copiar o conteúdo antigo dos alvos antes das limpezas (D-023); mais lento, para tirar dúvida de imagem |
| `gpu.xenos.direct_host_resolve` | `true` | `false` volta a passar pela cópia da EDRAM nos resolves (D-024); mais lento, para tirar dúvida de imagem |
| `gpu.xenos.merge_tiled_draws` | `true` | `false` volta a desenhar cada objeto três vezes, uma por faixa da imagem (D-026); mais lento, para tirar dúvida de imagem |
| `gpu.xenos.load_textures_directly` | `true` | `false` volta a converter as texturas passando por um buffer (D-028); mais lento, para tirar dúvida de imagem |
| `gpu.xenos.skip_unread_resolves` | `true` | `false` volta a fazer as cópias de imagem que nada lê (D-031); mais lento, para tirar dúvida de imagem |
| `apu.gain` | `1.0` | volume geral |
| `hid.vibration` | `true` | vibração |

## Diagnóstico

Cada execução de desenvolvimento por `scripts/run-game.ps1` grava em `logs/run/<data-hora>-<config>/`
o log do runtime e um `run.json` com `diagnostics` (crash, chamadas não
implementadas usadas, erros únicos). Em caso de problema, guarde essa pasta e o
save (`saves/user/`) e descreva onde aconteceu.

**Crash:** além do relatório no log, o jogo grava um dump completo
(`genrex_crash_<data-hora>.dmp`, memória do processo e pilhas de todas as
threads) na mesma pasta de logs, antes da caixa "genrex crashed". Ficam os 3
mais recentes; `GENREX_CRASH_DUMP=0` desliga. O dump contém memória do jogo e
não deve ser compartilhado. Leitura:

```powershell
py -3.13 -I scripts/read_crash_dump.py <dump.dmp>            # o que cada thread fazia
py -3.13 -I scripts/read_crash_dump.py <dump.dmp> --guest 0x4005E960:0x80
py -3.13 -I scripts/symbolize_crash.py <genrex.exe> <log>    # só o relatório do log
```

Problemas conhecidos e limitações: `docs/KNOWN_ISSUES.md`. Testes e ferramentas
de teste: `docs/TESTING.md`.
