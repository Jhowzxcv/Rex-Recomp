# Testes do port

## Testes próprios

| Comando | O que cobre |
|---|---|
| `py -3.13 -I -m unittest discover -s tests -v` | scripts Python (inspeção, codegen, importações, checagem do código gerado) |
| `pwsh -NoProfile -File tests/test_prepare_assets.ps1` | extração/cópia dos arquivos do jogo com ISO sintética |
| `pwsh -NoProfile -File tests/run_cpp_tests.ps1` | código C++ próprio sem o jogo: roteiro de entrada, tela de configurações e junção das faixas da imagem (D-026, exige as correções aplicadas no SDK) |
| `pwsh -NoProfile -File tests/test_winargs.ps1` | escape de argumentos da linha de comando (ida e volta pelo argv do CRT) |
| `pwsh -NoProfile -File tests/test_sdk_patches.ps1` | aplicação das correções do SDK (`scripts/lib/sdk-patches.ps1`) num SDK de mentira |

## Setup

`GENREX_SAC_STATE=0|1|2` simula a leitura do Controle Inteligente de Aplicativos
no `setup/setup.ps1` (D-020); `GENREX_SETUP_NOPAUSE=1` tira o "pressione uma tecla"
do `setup.bat`.

## Teste de fundo e desempenho

`run-game.ps1 -Hidden` roda o jogo numa área de trabalho separada do Windows: a
janela não aparece, não ganha foco, sem som, prioridade abaixo do normal e só com o
controle virtual. `-Adapter N` escolhe a placa, `-Affinity` limita os núcleos e
`-CaptureAt 40,60` grava `cap-040.png`, `cap-060.png` na pasta da execução.

```powershell
pwsh scripts/run-game.ps1 -Config Release -Hidden -InputScript tests/input/perf_skydive.txt -Seconds 95 -CaptureAt 40,80
```

`--genrex.log_fps=5` grava no log, a cada 5 s, FPS e tempos de quadro (p50, p95,
p99, pior). Com VSync ligado o FPS cai em degraus (60, 30, 20...): para comparar
versões, `--gpu.vsync=false`.

`scripts/bench.ps1` compara configurações ou executáveis no mesmo trecho do jogo, em
rodadas intercaladas, e grava `logs/bench/<data-hora>.json`:

```powershell
$o = @('--gpu.vsync=false')
.\scripts\bench.ps1 -Variants ([ordered]@{ antes = $o; depois = $o }) -Repeat 3 -Adapter 1 -Mission level_2 `
    -Exe @{ antes = 'out\bench\antes\genrex.exe'; depois = 'out\bench\depois\genrex.exe' }
```

A janela medida (`-From`/`-To`) conta da carga da missão. Não rode mais nada na placa
durante a medição.

Copie os builds (`.exe` e `.dll`) para `out/bench/<nome>/` antes: o próximo build
troca os arquivos de `out/build/`.

**Resistência em jogo:** `tests/input/new_soak.ps1` gera um roteiro de comandos
variados na 1ª fase (`-Minutes`, `-Seed`), para rodar com `-Hidden`; em paralelo,
`scripts/sample-memory.ps1` grava a memória do processo:

```powershell
.\tests\input\new_soak.ps1 -Minutes 20 -Out logs\soak-fase1.txt
.\scripts\run-game.ps1 -Config Release -Hidden -InputScript logs\soak-fase1.txt -Seconds 1265
```

**Abrir uma missão direto:** com a variável `GENREX_MISSION`, "Continue" num save do
começo da campanha abre a missão pedida em vez da queda livre. Valores: `action_1` a
`action_3` (sequências de ação), `hub_1` a `hub_5` (base Providence) e `level_1` a
`level_5`, `level_7`, `level_8`. Sem a variável, nada muda.

```powershell
$env:GENREX_MISSION = 'level_2'
.\scripts\run-game.ps1 -Config Release -Hidden -InputScript tests\input\perf_mission.txt -Seconds 105 -CaptureAt 70,100 -Saves saves\teste
$env:GENREX_MISSION = $null
```

Use sempre uma cópia do save (`-Saves`): a missão aberta assim grava checkpoint nele.

**Todas as missões de uma vez:** `scripts/soak-missions.ps1` abre cada missão, joga alguns
minutos com comandos variados e anota crash, erros e FPS em `logs/soak/`. Se a imagem parar
entre duas capturas, pede o dump na hora e avisa "IMAGEM PARADA" (P-009):

```powershell
.\scripts\soak-missions.ps1 -SaveFrom saves\teste -Minutes 5 -Adapter 1
```

**O meio das missões:** o save guarda o número do checkpoint (`docs/REVERSE_ENGINEERING.md`
§ Save). `scripts/save_checkpoint.py` cria uma cópia dele em outro ponto, e "Continue" abre a
missão ali, sem `GENREX_MISSION`. O teste de resistência faz isso sozinho com `-Checkpoints`:

```powershell
py -3.13 -I scripts\save_checkpoint.py saves\teste --set 5 --out saves\teste-cp5
.\scripts\soak-missions.ps1 -SaveFrom saves\teste -Missions level_2 -Checkpoints 1,2,3 -Minutes 2 -Adapter 1
```

- **Só use números que existem na missão:** com um número além do último, o próprio jogo lê fora
  da lista dele e fecha com erro. Não é defeito do port. `level_2` vai de 0 a 7.
- **Erro inofensivo no log:** `EVO_Boss_Quarry.fsb` (em `level_3`) é pedido pelo jogo, mas não
  existe no disco.

**Tempo de GPU por passe ou por shader** (só desenvolvimento, fora do build normal):

```powershell
git -C third_party/rexglue-sdk apply ../../patches/dev/gpu-profiler.patch
$env:GENREX_SDK_PATCHES = 'manual'; pwsh scripts/build-game.ps1 -Config Release
$env:GENREX_GPU_PROFILE = 'passes'   # ou 'shaders', ou 'linha'; o resumo sai no log
```

`linha` mostra a cada 10 s um quadro inteiro em ordem (linhas `gpulinha:`): cada
troca de alvo, cópia entre alvos e resolve, com o tempo — é o modo que mostra
trabalho desperdiçado.

Para desfazer: `git -C third_party/rexglue-sdk apply -R ../../patches/dev/gpu-profiler.patch`.

## Mudanças no SDK

O submódulo aponta para o repositório oficial do ReXGlue, sem fork. As correções do
projeto ficam em `patches/rexglue-sdk/*.patch` e o `build-sdk`/`build-game` as aplica
sozinho (D-021). Para mudar uma delas: `$env:GENREX_SDK_PATCHES = 'manual'`, editar e
compilar em `third_party/rexglue-sdk`, e gravar com
`git -C third_party/rexglue-sdk diff --output=<caminho do patch> -- <arquivos>`.

## Roteiro de entrada (controle virtual "script")

Para rodar o jogo sem teclado nem controle físico — testes de menu, de missão e de
regressão — o projeto tem um driver de entrada próprio (`src/genrex_input_script.cpp`),
registrado como módulo de código no `main.cpp`. Ele cria um controle de Xbox 360
virtual, sempre conectado, que segue um roteiro com tempos.

```powershell
pwsh scripts/run-game.ps1 -InputScript tests/input/boot_to_menu.txt -Seconds 60
```

`-InputScript` define `GENREX_INPUT_SCRIPT`, passa `--hid.drivers=script` (só o
controle virtual: controles físicos e teclado ficam de fora, então o roteiro é o
usuário 0) e `--hid.background_input=true` (a janela pode ficar sem foco). Cada
evento aparece no log do runtime como `script: t=12.00s linha 3: ...`.

Uma linha por evento: `<início_s> <duração_s> <ação> [argumentos]`, `#` comenta.

| Ação | Argumentos | Exemplo |
|---|---|---|
| `press` | botões separados por `+`: `A B X Y START BACK LB RB LS RS UP DOWN LEFT RIGHT GUIDE` | `10 0.2 press START` |
| `stick` | `L` ou `R`, `x`, `y` (−32768..32767; y positivo = cima) | `20 3 stick L 0 32767` |
| `trigger` | `L` ou `R`, pressão 0..255 | `25 1 trigger R 255` |

- Uma linha só com `mission` divide o roteiro: o que vem antes (os menus) é repetido até o
  jogo carregar uma missão, e os tempos do que vem depois contam da carga. Se nada carregar
  em 120 s, o jogo é derrubado de propósito e grava o dump das threads (P-006).
- O início é em segundos desde que o driver iniciou (boot do jogo), ou relativo ao
  início do evento anterior com `+` (`+1.5 0.2 press A`).
- O intervalo ativo é `[início, início + duração)`. Eventos simultâneos combinam:
  botões somam; eixo e gatilho ficam com o último evento ativo da lista.
- Erro no roteiro impede o driver de iniciar (a mensagem vai para o log) — nunca
  roda um roteiro pela metade.
- Os tempos dependem da velocidade do boot; roteiros longos devem ter folga e ser
  conferidos com capturas de tela.

## Controle ao vivo, câmera lenta e ferramenta de memória

`run-game.ps1 -Live` liga o modo ao vivo do controle virtual: cada linha acrescentada
a `logs/live-input.txt` vira um evento a partir do instante em que é lida (o driver
lê a cada leitura de controle do jogo, ≥ 50 ms). `scripts/pad.ps1` escreve as linhas:

```powershell
pwsh scripts/pad.ps1 "START"                       # botão (0,2 s)
pwsh scripts/pad.ps1 "A 1.5"                       # segurar
pwsh scripts/pad.ps1 "stick L -32000 0 2; +2 0.2 press X"
pwsh scripts/pad.ps1 "speed 0.2"                   # câmera lenta (relógio + vblank)
pwsh scripts/pad.ps1 "set gpu.vsync false"         # qualquer configuração do runtime
pwsh scripts/pad.ps1 "mem scan f32 range 1 10000"  # ferramenta de memória
```

| Comando | Efeito |
|---|---|
| `speed <f>` | `rex::Clock::SetGuestTimeScalar(f)` e `gpu.vblank_rate = 60·f` (0,05 a 4). Abaixo de ~0,1 o jogo lê o controle muito raramente (a 0,05, a cada ~13 s), e os comandos só são processados nessas leituras — use 0,2 como "lento". |
| `set <nome> <valor>` | `REX_SETTINGS().SetText` em tempo de execução. |
| `mem scan <tipo> <valor>` / `mem scan <tipo> range <min> <max>` / `mem snap <tipo>` | Busca nos heaps de dados do jogo (0x00010000–0x30000000, 0x40000000–0x70000000, imagem, RAM física), tipos `f32 u32 u16 u8`, big-endian. |
| `mem next eq <v>` / `changed` / `unchanged` / `decreased` / `increased` / `range <a> <b>` | Filtra os candidatos (por bloco de 64 KiB). |
| `mem list` | Até 40 candidatos com o valor atual, no log. |
| `mem write <end> <tipo> <v>` / `mem freeze ...` / `mem unfreeze [end]` | Escreve uma vez / reescreve a cada leitura de controle. |
| `crash` | Crash de teste numa thread do jogo (lê o endereço guest 0), para conferir o dump automático (D-017). |

Cada acesso confere a proteção real da página no host (`VirtualQuery`): a checagem do
SDK olha só o estado do guest, e ler uma página protegida no host derrubou o jogo
uma vez (13/12, `0x44990000`).

**Achado (13/12, queda livre):** `0x43F24C78` (f32) acompanha a barra de vida
(103,8 → 55,2 com dano, −10,6 na morte, 113,6 no checkpoint), mas congelá-lo não
impede a morte — é o valor exibido pela barra, não a vida usada nas regras. A vida
real continua a achar (próximo passo: filtrar a partir da morte com `increased`
no renascimento e confirmar escrevendo, sem confiar só na barra).
