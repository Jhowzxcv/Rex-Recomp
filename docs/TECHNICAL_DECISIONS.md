# Decisões técnicas

Cada decisão tem número, data, motivo e alternativas. "Provisória" = revisar
quando houver evidência do binário.

## D-001 — Fundação: ReXGlue SDK v0.14.0 (2026-12-13)
- **Escolha:** ReXGlue SDK, tag `v0.14.0` (commit `54dc932a01b0`, 2026-12-09),
  submódulo em `third_party/rexglue-sdk` com submódulos recursivos (~496 MB).
- **Motivo:** recompilador estático + runtime completo (kernel/XAM, VFS com
  GDFX/STFS/SVOD, XMA via FFmpeg, D3D12 e Vulkan, XInput/SDL3), `rexglue init`
  e codegen integrados ao CMake, release estável de 4 dias atrás, nightlies
  diárias, ~1,4 mil estrelas, mais de 200 ports públicos com o tópico `rexglue`.
  Licença BSD-3-Clause (com atribuição ao Xenia, também BSD-3).
- **Alternativas:** XenonRecomp (MIT, último push 2025-08-04) só traz o
  recompilador; o runtime do UnleashedRecomp é GPL-3.0 e específico do jogo.
  O recompilador do rexdex é a geração anterior.
- **Risco:** a API do SDK muda entre versões (aviso no README). Atualizar de
  versão só com motivo registrado aqui.

## D-002 — SDK compilado do código-fonte junto com o projeto (2026-12-13)
- **Escolha:** `REXSDK_DIR=third_party/rexglue-sdk` (o SDK entra por
  `add_subdirectory` e compila com o projeto). O `rexglue.exe` para o
  `rexglue init` vem de um build+install do mesmo submódulo
  (`out/install/win-amd64`).
- **Motivo:** a Fase 4 provavelmente exige corrigir exports do kernel/XAM
  (a auditoria encontrou stubs relevantes, ver `docs/KNOWN_ISSUES.md`).
  Com o fonte no projeto, cada correção é um commit no submódulo (branch
  local `genrex/v0.14.0`), auditável e reproduzível.
- **Alternativa:** pacote pronto `rexglue-sdk-0.14.0-win-amd64.zip` (104 MB) —
  fica como plano B se o build do SDK falhar.

## D-003 — Toolchain fixado (2026-12-13)
- CMake **4.5.1** e Ninja **1.13.2** portáteis em `tools/`, baixados das
  releases oficiais com SHA-256 conferido (`scripts/setup-toolchain.ps1`).
- **Visual Studio 2026 Build Tools** (MSVC x64, Windows 11 SDK 10.0.26100,
  componente Clang do VS). O SDK exige Clang **≥ 22** no Windows
  (`CMakeLists.txt:114-125`) e usa `clang`/`clang++` (driver GNU, ABI MSVC) com
  `-march=x86-64-v2` e C++23 (`CMakePresets.json`).
- **Instalado (2026-12-13):** VS Build Tools 18.13 (catálogo 18.13.12503.80)
  em `C:\Program Files (x86)\Microsoft Visual Studio\18\BuildTools`, com
  **Clang 22.1.3** (`VC\Tools\Llvm\x64\bin`) e Windows SDK 10.0.26100.0.
  Atende o mínimo do SDK; é o compilador do projeto.
- Plano B, não usado: LLVM oficial **23.1.7** portátil
  (`clang+llvm-23.1.7-x86_64-pc-windows-msvc.tar.xz`, sha256
  `3e54d03209f260e806a303304766ce1c8451b931f846fbfb94938416c632eac0`),
  disponível como `setup-toolchain.ps1 -Only llvm`.
- 7-Zip **26.06** portátil (`tools/7zip`, fonte `github.com/ip7z/7zip`, ligada
  pelo 7-zip.org) para abrir pacotes do jogo; sem instalação no sistema.
- Build do SDK: `scripts/build-sdk.ps1` (procedimento oficial do SDK, uma
  configuração por vez, logs em `logs/build/`).
- Ghidra **12.2** + XEXLoaderWV **12.2** para a Fase 2. **Correção (13/12):** o
  Ghidra 12.2 exige Java ≥ 25 (`Ghidra/application.properties`:
  `application.java.min=25`); o JDK 23 da máquina não serve. Instalado o
  **Temurin 25.0.5.1+2** portátil em `tools/jdk` (release oficial
  `adoptium/temurin25-binaries`, SHA-256 `849d380a…c5eb5b` conferido), usado só
  via `JAVA_HOME` dentro de `scripts/ghidra-analyze.ps1`. A extensão é instalada
  em `tools/ghidra/Ghidra/Extensions/XEXLoaderWV` na primeira análise.
- Adiados até serem necessários: RenderDoc/PIX (Fase 5), WinDbg (Fase 4).

## D-004 — Backend gráfico: D3D12 primeiro (provisória, 2026-12-13)
- `gpu.driver=any` seleciona D3D12 no Windows
  (`docs/site/pages/devices/graphics.md:16`). A comunidade relata D3D12 mais
  maduro que Vulkan no Windows (issue #447 do SDK: Vulkan lento com
  `readback_resolve=full`). Vulkan fica para comparação de defeitos.

## D-005 — Projetos de referência fora do código (2026-12-13)
| Projeto | Licença | Último push | Uso |
|---|---|---|---|
| sp00nznet/360tools | MIT | 2026-06-18 | ferramentas/playbook de port ReXGlue; reaproveitável com atribuição |
| 760hdz-creator/Xbox360-Recomp-Tools | MIT | 2026-12-06 | catálogo de armadilhas, benches de XMA; reaproveitável |
| hedge-dev/XenonRecomp | MIT | 2025-08-04 | segunda opinião de jump tables (XenonAnalyse) |
| hedge-dev/XenosRecomp | MIT | 2026-11-14 | estudo de shaders Xenos |
| rexglue/demo-iruka | BSD-3 | 2026-02-24 | layout de projeto (desatualizado vs v0.14.0) |
| gb92/ProjectRecomp (THP8) | BSD-3 | 2026-09-04 | exemplo de port completo |
| hedge-dev/UnleashedRecomp | **GPL-3.0** | 2026-11-28 | só leitura de arquitetura; **nenhum código copiado** |
| crazyriddler/rexglue-native-kit | **sem licença** | 2026-10-01 | só leitura; nenhum código copiado |
| zeroKilo/XEXLoaderWV | **sem licença** | 2026-11-17 | usado como ferramenta no Ghidra; não redistribuir |

Clones só sob demanda em `references/` (gitignored), com o commit anotado aqui.

## D-006 — Engine não presumida (provisória, 2026-12-13)
- Evidência pública: rótulo `tech-physics-physx` na issue #1911 do
  `xenia-project/game-compatibility` (PhysX confirmado como tecnologia). O jogo
  saiu também para Wii e 3DS, o que aponta para tecnologia própria da Virtuos e
  não para Unreal Engine 3 — **hipótese**, não fato.
- Confirmar na Fase 2 por bibliotecas estáticas do XEX, strings e extensões dos
  arquivos do disco (`.bik`, `.swf/.gfx`, `.xwb/.xsb`, pacotes próprios).
- Consequência provável: PhysX usa matemática vetorial intensa; avaliar
  `[vector_math]` `exact` nas instruções da física se houver divergência
  (padrão do SDK é `fast`, `docs/site/pages/reference/manifest.md:204`).

## D-007 — Material proprietário isolado (2026-12-13)
- `assets/`, `generated/`, `logs/`, `tools/`, `references/` no `.gitignore`.
- Nenhum agente recebe XEX, assets, ISO ou `generated/`. Codex/Antigravity
  recebem só código próprio, trechos do SDK (BSD-3) e logs sanitizados.

## D-008 — Projeto ReXGlue na raiz do repositório (2026-12-13)
- `rexglue init --project-name genrex --xex-path ./assets/default.xex --project-root .`
  roda na raiz; ele escreve `CMakeLists.txt`, `CMakePresets.json`,
  `genrex_manifest.toml`, `src/main.cpp` e `src/genrex_hooks.cpp`. Por isso
  esses arquivos ainda não existem: são criados na Fase 3.

## D-009 — Xenia Canary como referência (2026-12-13)
- Build já instalada: `canary_experimental@29311ddcd` (2026-05-26) em
  `C:\Emuladores\Xenia`. Só para baseline e comparação; nunca faz parte do port.

## D-010 — Orquestração de agentes (2026-12-13)
- Codex CLI 0.173.0 (padrão `gpt-6.2-sol`, esforço high) para baixo nível;
  `-s read-only` em análise, worktree próprio em implementação.
- Antigravity CLI 1.5.22 (`gemini-4-neon-high`) para pesquisa/RE/QA;
  modelos Claude do agy para revisão cruzada.
- Resultado de agente só entra depois de revisão + teste do Lead
  (ver `AGENTS.md`).

## D-011 — Assets extraídos com o extrator do próprio SDK (2026-12-13)
- **Escolha:** `scripts/prepare-assets.ps1` extrai a imagem com
  `rexglue vfs dump` (GDFX/STFS/SVOD do SDK, BSD-3) para `assets/`, confere o
  `default.xex` (XEX2, Title ID `415608AD`) e grava inventário com SHA-256 de
  cada arquivo em `logs/assets/`. Aceita também pasta já extraída.
- **Motivo:** um extrator só (o mesmo VFS que o runtime usa); pasta solta
  facilita a Fase 2 (formatos dos arquivos) e o Xenia; `rexglue init` exige o
  XEX dentro da raiz do jogo.
- **Alternativa guardada:** o manifesto e o runtime aceitam a própria ISO como
  `game_root` (`manifest.md:59-63`, `title.game_root`), sem extrair. Usar se o
  disco apertar (a extração ocupa ~o tamanho da imagem).

## D-012 — Funções extras num include próprio (2026-12-13)
- `config/functions.toml` (versionado) entra em `[entrypoint].includes`; o
  manifesto gerado pelo `init` fica quase intocado.
- `scripts/codegen_errors.py --apply` acrescenta **só** alvos de `bl` com
  "has a target in no function" (início de função por definição,
  `getting-started.md` "Fix Analysis Errors"). Alvos de `b`, millicode e
  "has no CallEdge" exigem revisão no disassembler — nada de `--force`.
- `scripts/codegen.ps1 -Apply` repete codegen → aplicar até passar ou sobrar
  só revisão manual.
- Para alvos de `b`, o procedimento do SDK (achar no disassembler o início da
  função que contém o alvo) é feito com o `functions.csv` do Ghidra
  (`codegen_errors.py --ghidra-functions`, menor função que contém o endereço).
  Só é aplicado com `-ApplyGhidra`, e a entrada leva o nome da função do Ghidra
  no comentário para revisão.

## D-013 — Pastas de execução fora do build (2026-12-13)
- `scripts/run-game.ps1`: `app.log_root` = `logs/run/<data>-<config>/`,
  `app.user_root` = `saves/user`, `app.cache_root` = `saves/cache`
  (gitignored), para saves e cache sobreviverem a rebuilds e à troca de
  Debug/Release. `-Seconds N` encerra o processo para testes de fumaça.
- `scripts/run-xenia-baseline.ps1`: só opções de linha de comando; saves e
  cache do Xenia em `saves/xenia/`; a configuração do usuário é copiada antes e
  restaurada se o Xenia a regravar.

## D-014 — Tabela de salto declarada à mão quando a detecção erra (2026-12-13)

O codegen detecta tabelas de salto (`bctr`) lendo entradas até a primeira
inválida. Num `switch` sem verificação de limite (default `__assume(0)`), as
entradas de valores que nunca ocorrem podem conter lixo que ainda cai numa região
de código. Em `sub_824D6108` o caso 13 apontava para o endereço de retorno de um
`bl` dentro de outra função, e o código gerado não compilava.

Decisão: declarar a tabela em `config/switch_tables.toml` (`[[switch_tables]]`),
com o caso falso como rótulo 0, que o codegen emite como `__builtin_trap()`. Cada
entrada leva a prova no comentário (quadro de pilha incompatível, endereço de
retorno etc.). `scripts/check_generated.py` roda depois de todo codegen e acha
`goto` para rótulo inexistente nas 122.500 funções sem compilar.
Rejeitado: `--force` (esconderia o erro) e editar `generated/` (é saída de build).

## D-015 — Controle virtual por roteiro para testes (2026-12-13)

Testes de menu e missão precisam de entrada reprodutível, e o teclado do
proprietário não pode ser disputado em segundo plano. O SDK não tem chamada para
injetar estado de controle; o caminho suportado é um driver de entrada
(`IInputDriver`). Decisão: driver "script" num módulo de código do projeto
(`src/genrex_input_script.cpp`, registrado em `GenrexApp::OnRegisterModules`),
ligado só por `--hid.drivers=script`, lendo o roteiro de `GENREX_INPUT_SCRIPT`.
Formato e uso em `docs/TESTING.md`. O analisador é cabeçalho sem estado, testado
em C++ (`tests/run_cpp_tests.ps1`).

## D-016 — XOVERLAPPED das conquistas zerado na criação (2026-12-13)

Crashes no playtest (3 sessões, 2–5 min de jogo, sempre depois de lutas) na
thread de render (guest 0x1A): `sub_82FC8590` (paleta de ossos de modelo
animado) e `sub_8225BFC8` (`IsKindOf`) lendo objetos já destruídos. Toda sessão
com crash teve antes `DeliverAPCs: normal_routine 00000034 not found`.

Causa, medida com hooks de diagnóstico (T-023): o gerenciador de conquistas é
criado no boot (`sub_82F1FDF0`, `operator new` de 0x7C bytes) e o construtor não
inicializa o XOVERLAPPED em +0x58 — o jogo só preenche o hEvent. O bloco vem
reciclado do heap; +0x68 (`pCompletionRoutine`) traz 0x34, o cabeçalho de
tamanho de um bloco liberado. A cada `XUserWriteAchievements` o runtime
enfileira esse valor como APC; o APC acorda a thread principal dentro da espera
alertável `sub_82314E00` (chamador 0x82314E2C), que só repete a espera quando o
resultado é -1 e sai com 0xC0 como se o job de render tivesse terminado. As
threads ficam desencontradas e a destruição de objetos (lutas) vira
uso-depois-de-liberar no render.

Decisão: hook próprio em `0x82F1FE18` (logo após o `operator new`) que zera os
0x1C bytes do XOVERLAPPED, como a memória nova do console — o jogo não usa
rotina de conclusão. Um vigia em `0x82449BF4` registra no log qualquer espera
alertável interrompida por APC (com o chamador), porque neste jogo isso quebra
a sincronia.

Rejeitados: os guardas do Codex que pulam ponteiros ilegíveis em
`sub_82FC8590`/`sub_8225BFC8` (tratam o sintoma; o crash migrou para outro ponto
na sessão seguinte) e mudar o SDK para ignorar APCs inválidos (mais geral, mas
exigiria manter um patch do submódulo; o hook resolve na origem).

## D-017 — Dump automático no crash (2026-12-14)

O relatório do runtime traz só a pilha da thread que caiu. Os crashes de
playtest (D-016) dependiam do que outra thread fazia, e cada repetição custa
minutos de jogo. Decisão: filtro de exceção próprio (`src/genrex_crash_dump.cpp`),
instalado em `GenrexApp::OnRun` — depois do runtime, por cima dele —, que grava
`genrex_crash_<data-hora>.dmp` em `app.log_root` **antes** do relatório e da
caixa "genrex crashed" (que congela o processo até ser fechada) e depois repassa
a exceção ao filtro do runtime.

Conteúdo (nível `game`, padrão): pilhas e contexto de todas as threads, mapa de
memória, a memória do guest abaixo de 0xA0000000 (heaps, pilhas, imagem), a RAM
física do guest uma vez só (as janelas 0xA0000000+ são apelidos dela) e as
imagens do `genrex.exe` e das `rex*.dll`. ~0,75 GB e ~1 s, contra 3,8 GB e
9,6 s do `MiniDumpWithFullMemory` (que repete a RAM física 4× e leva buffers da
GPU e DLLs do driver). `GENREX_CRASH_DUMP=mini` tira a RAM física,
`full` grava tudo, `0` desliga. Ficam os 3 dumps mais recentes. As faixas são
coletadas no crash em vetor estático (sem heap) e o `dbghelp.dll` vem só do
System32. Leitura: `scripts/read_crash_dump.py` (pilhas de todas as threads
traduzidas para `sub_XXXXXXXX`, memória guest por endereço). O dump contém
memória do jogo e fica nesta máquina (regra 1).

## D-018 — Tela de configurações antes do jogo (2026-12-14)

O jogo abria direto, com as opções só no `genrex.toml` ou no F4 (que vale só
para a sessão: o runtime não grava o arquivo). Decisão: `Rex-Recomp.exe`
(`launcher/`), programa próprio em Win32 + Direct3D 11 + Dear ImGui (a cópia do
SDK, licença MIT, compilada no nosso CMake sem ligar ao runtime). Lê o
`genrex.toml` ao lado, mostra Vídeo / Áudio / Controles / Jogo, grava só as
chaves que gerencia (`launcher/launcher_config.h`, editor por linhas que
preserva `title.game_root`, `hid.drivers` e comentários; testado em
`tests/cpp/test_launcher_config.cpp`) e inicia o `genrex.exe` com as mesmas
pastas do pacote. Navega por teclado e controle; START joga, Esc fecha. O
atalho da área de trabalho aponta para ele; `jogar.bat` segue abrindo direto.

Taxa de quadros (T-025): o jogo desenha um quadro por vblank do console. Com
VSync o runtime gera o vblank a `gpu.vblank_rate` (0 = 60 Hz do modo de vídeo);
sem VSync, o mais rápido possível. `gpu.frame_limit` limita só a apresentação,
não o jogo. Por isso a tela oferece "Taxa de quadros" em vez de VSync + limite:
60 (original), taxa do monitor (VSync com `gpu.vblank_rate` = frequência lida
do DWM), 30 (vblank a 30 Hz) e sem limite (VSync desligado).

O FPS mostrado no jogo (F5, `genrex.show_fps`) é um overlay próprio que conta
as chamadas do jogo a `VdSwap` (hook em `0x824C4B10`), porque os contadores de
desempenho do runtime vêm desligados no build Release.

Ícone (2026-12-14): o atalho e a janela da tela usam o ícone do título que o
`rexglue init achievements` extrai do `default.xex` do jogador
(`metadata/icons/title.png`), convertido para `dist/genrex/icon.ico` pelo
`package-dist` (`-Shortcut` cria o atalho). A extração passou do
`init-project` — que para quando o projeto já existe, como num clone — para o
`prepare-assets`, com reserva no `package-dist`. Nenhuma imagem do jogo entra
no repositório.

## D-019 — Instalação automática: game/ e setup/ (2026-12-14)

Fluxo para quem baixa: clonar, deixar a cópia do jogo em `game/` (ISO ou pasta
com `default.xex`; tudo ali é ignorado pelo git, menos o README) e dar dois
cliques em `setup/setup.bat`. O `setup.bat` chama o `setup.ps1` no Windows
PowerShell 5.1 (que todo Windows tem) com `-ExecutionPolicy Bypass` só para
esse processo; ele confere Git, Python 3.13 e PowerShell 7 (instala pelo
winget com a confirmação da pessoa, que aceita as licenças nas telas do
winget) e continua no PowerShell 7 com os scripts do projeto: submódulo, VS
Build Tools (instalador oficial, UAC e licença na tela), CMake e Ninja
(`setup-toolchain -Only`), SDK só em Release, `prepare-assets` a partir de
`game/`, `codegen`, `build-game` e `package-dist -Shortcut`. Cada etapa pula
o que já está pronto; o passo a passo manual continua em `docs/INSTALL.md`.

Barra de progresso no console: cada etapa roda num thread job e duas barras
(`Write-Progress`) mostram o geral, com pesos pelo tempo medido do zero, e a
etapa, que segue o contador do Ninja (`[N/M]` do log) e os GB copiados. O
progresso interno dos scripts fica silenciado. Os scripts Python passam a
rodar com `-X utf8` (o `-I` ignora `PYTHONIOENCODING`).

Limpeza na mesma mudança: saíram `jogar.bat` + `scripts/play.ps1` (o atalho e
a tela de configurações os substituem) e um arquivo vazio de experimento; os
padrões com caminhos desta máquina viraram `game/extracted` e `GENREX_XENIA`.

## D-020 — Setup: Controle Inteligente de Aplicativos e política de execução (2026-12-14)

O primeiro teste em outro PC (T-027) mostrou dois bloqueios do próprio Windows
e do antivírus, não do projeto. Decisões:

- **Controle Inteligente de Aplicativos (Smart App Control):** ligado, o Windows
  recusa todo executável sem assinatura conhecida, e os do Rex-Recomp são
  compilados na máquina de cada um — não há como assiná-los por pessoa, e
  certificado é serviço pago (fora do escopo). O setup lê
  `HKLM\...\CI\Policy\VerifiedAndReputablePolicyState` antes de instalar
  qualquer coisa: 1 (ligado) para com a explicação e o caminho para desligar
  (decisão da pessoa; o setup nunca altera isso); 2 (avaliação) só avisa.
  `-IgnoreSmartAppControl` segue mesmo assim; `GENREX_SAC_STATE` simula o
  valor nos testes. Falhas com `0xC0E90002` em qualquer etapa ganham a mesma
  explicação.
- **Conferência do SDK:** o `build-sdk` confere se o `rexglue.exe` compilado
  roda e dá erro claro; antes o código de saída da linha informativa
  `--version` decidia, sem explicação, o resultado da etapa.
- **Política de execução:** o `setup.bat` passa `-ExecutionPolicy RemoteSigned`
  (o Windows PowerShell vem com Restricted), em vez de `Bypass`, que é padrão
  frequente em heurísticas de antivírus; o PowerShell 7 reabre o script sem
  `-ExecutionPolicy` (o padrão dele, RemoteSigned, basta para um clone). Reduz
  o risco de falso positivo, sem garantia. Quem baixou o ZIP (sem submódulo)
  recebe a instrução do `git clone` antes de qualquer script rodar.

## D-021 — Correções do SDK como patches aplicados no build (2026-12-23)

O gargalo do jogo é a placa de vídeo, e o código que gera os shaders é do SDK. O
submódulo continua apontando para o repositório oficial, na versão fixada (D-001);
as mudanças do projeto ficam em `patches/rexglue-sdk/*.patch`.

- `scripts/lib/sdk-patches.ps1` roda no início do `build-sdk` e do `build-game`.
  Já aplicado: não toca nos arquivos (o build incremental continua valendo). Patch
  novo, alterado ou retirado: desfaz o conjunto antigo, guardado na pasta git do
  submódulo, e aplica o atual — quem atualiza com `git pull` só roda o setup de novo.
- Mudança local que conflita para o build com aviso; nunca é apagada pelo script.
- `ignore = dirty` no `.gitmodules`: o submódulo com patches não aparece como
  modificado no `git status`.
- Alternativa descartada: fork do SDK. Exigiria outro repositório público para
  manter e esconderia o que é mudança nossa; o patch mostra exatamente isso.
- `patches/dev/gpu-profiler.patch` (tempo de GPU por passe e por shader) não é
  aplicado pelo build: é ferramenta de medição (`docs/TESTING.md`).

## D-022 — Shaders de pixel com multiplicação comum (2026-12-23)

No console, zero vezes qualquer coisa é zero, até infinito e NaN; no PC, não. O
tradutor do SDK reproduz a regra com três instruções a mais **por multiplicação**,
e arredonda recíprocos, raízes e logaritmos para a precisão do console. O maior
shader da queda livre ficava com 2.218 instruções.

- **Multiplicação comum nos shaders de pixel.** A diferença só existe para zero ×
  infinito ou NaN; por isso as operações que criam infinito (recíproco, raiz
  inversa, log, exp) passam a ter resultado limitado a ±1e30. Os shaders de
  vértice continuam exatos: a posição de um mesmo vértice tem de sair idêntica em
  passes diferentes.
- **Variante para texturas simples.** Quando todas as texturas do shader são sem
  sinal, fracionárias e sem ajuste de expoente ou de LOD na constante (35 de 35 na
  cena medida), o shader pula o tratamento desses casos e usa a amostragem normal
  da placa em vez de calcular as derivadas. O bit entra na chave do pipeline; se o
  jogo mudar a constante, outra variante é usada.
- **Suposição assumida:** infinito ou NaN vindos de vértice, constante ou textura
  de ponto flutuante e multiplicados por zero dariam resultado diferente. Foi
  procurado com um build de verificação (T-028); não apareceu nas cenas testadas.
- **Volta ao modo fiel:** `--gpu.xenos.exact_pixel_shader_math=true` (ou
  `exact_pixel_shader_math = true` em `[gpu.xenos]`), para comparar imagem.
- Descartados: `mad` no lugar de `mul`+`add` (sem ganho); testar só o resultado da
  multiplicação (metade do ganho); min/max nativos do D3D (tratam NaN de outro
  jeito, e há NaN legítimo no jogo).

## D-023 — Limpezas de tela sem cópia prévia (2026-12-23)

O jogo limpa os alvos de desenho desenhando um retângulo por cima. Como a EDRAM do
console é uma memória só e cada alvo do PC é uma textura separada, o SDK copiava o
conteúdo antigo de um alvo para o outro **antes** da limpeza que o apagava: ~4 ms
de um quadro de 25 ms na placa integrada.

- **O que muda:** antes de um desenho em lista de retângulos, o vertex shader é
  executado na CPU (o SDK já fazia isso para estimar a altura) e, se o desenho
  sobrescreve com certeza todos os pixels do retângulo, a cópia deixa essa área de
  fora.
- **Só entra o caso garantido:** um retângulo alinhado aos eixos, todas as amostras
  ligadas, sem descarte de pixel nem profundidade escrita pelo shader, teste de
  profundidade e estêncil sempre verdadeiro, profundidade **e** estêncil escritos por
  inteiro, cor com máscara completa e sem mistura. Qualquer dúvida mantém a cópia.
- A área dispensada é arredondada para dentro em múltiplos de 8 pixels; as bordas
  continuam sendo copiadas.
- **Volta ao comportamento anterior:** `skip_overwritten_edram_transfers = false` em
  `[gpu.xenos]`.

## D-024 — Resolve direto para a memória (2026-12-23)

Depois de desenhar, o jogo manda copiar o alvo da EDRAM para a memória (o "resolve"),
de onde ele é lido como textura. O SDK fazia isso em dois passos: textura do PC →
cópia da EDRAM → memória. Eram ~9 ms de um quadro de 23 ms na placa integrada.

- **O que muda:** um compute shader só (`resolve_host.cs.hlsl`) lê a textura do PC e
  escreve direto na memória, já no formato em blocos do console. Substitui um esboço
  que o SDK trazia com o mesmo nome e que ainda passava pela cópia da EDRAM.
- **O que entra:** alvos sem e com MSAA 4x, profundidade D24S8 e cor 8_8_8_8 sem
  conversão, em qualquer resolução interna (acima de 1x, desde o patch 0004). O resto
  (outros formatos, MSAA 2x) continua no caminho antigo.
- **Acima de 1x** a memória é outra: cada grupo de 4x1 pixels do jogo vira
  escala_x × escala_y grupos de 4 pixels do PC, coluna por coluna. São shaders próprios,
  para os de 1x não ficarem mais lentos.
- **Área dividida entre dois alvos:** os mapas de sombra são limpos como 4x e
  desenhados como 1x, e a posse da EDRAM fica intercalada em 128 pedaços. Pedaços da
  mesma coluna são unidos, e um resolve 1x aceita ler de um alvo 4x.
- **Corrige um erro do SDK:** no resolve de profundidade 4x, o shader antigo lia a
  amostra errada em 4 de cada 40 pixels, onde a EDRAM troca as metades do bloco. O
  caminho direto não tem esse erro; é a única diferença de resultado entre os dois.
- **Volta ao comportamento anterior:** `direct_host_resolve = false` em `[gpu.xenos]`.

### Vários patches
`git apply` com vários arquivos confere cada um contra o disco, sem os anteriores, e
recusa um patch que mexe perto do que outro mudou. `Sync-GenRexSdkPatches` agora
junta todos num arquivo só antes de aplicar. Ao desfazer, junta só para conferir e tira
um por um, do último para o primeiro: tudo junto, o git deixa para trás um arquivo que um
patch cria e outro muda, e o próximo conjunto não entra mais ("already exists").

## D-025 — Abrir uma missão direto, para testes (2026-12-23)

Medir e procurar crash fora da 1ª fase exigia jogar a campanha até lá. O roteiro da
campanha é do próprio jogo e carrega cada fase ao receber um evento
(`load_action_1`, `load_level_2`...), todos pela mesma função (`sub_82FEB0F0`).

- **O que muda:** um gancho nessa função grava no log qual missão está carregando — útil
  em todo relatório de crash — e, com `GENREX_MISSION` definida, troca o evento do
  "Continue" pelo da missão pedida. Sem a variável, o jogo não muda.
- **O que não é:** seleção de fases para o jogador. A missão abre com o save do começo da
  campanha, sem as melhorias que o jogador teria, e grava checkpoint nele.
- O roteiro de entrada ganhou a linha `mission`: o que vem antes é repetido até a missão
  carregar, e o que vem depois conta a partir da carga. Os testes deixam de depender da
  velocidade da abertura.

## D-026 — As faixas da imagem desenhadas de uma vez (2026-12-23)

A imagem de 1280x720 com MSAA 4x não cabe nos 10 MB da EDRAM. O jogo usa o recurso do
console para isso (*predicated tiling*): a mesma lista de comandos roda três vezes, uma por
faixa horizontal (256 + 256 + 208 linhas). No console, a 1ª passada mede onde cada objeto
aparece, e as outras pulam os que não tocam a faixa. O SDK responde sempre "na tela
inteira", então **todo objeto era desenhado três vezes**: 6332 desenhos num quadro da
selva, com 20,7 dos 34,6 ms do quadro gastos só em geometria na placa integrada.

- **O que muda:** o PC não tem o limite da EDRAM. A 1ª faixa é desenhada em alvos com a
  altura da imagem inteira, os desenhos das outras duas são pulados, e a cópia final de
  cada faixa lê as linhas dela nesses alvos.
- **Por que não medir os objetos, como o console:** exigiria calcular os vértices na CPU ou
  esperar a GPU no meio do quadro, e um objeto em duas faixas continuaria desenhado duas
  vezes.
- **Quem decide** é `tiled_pass.h`, lógica pura, testada em
  `tests/cpp/test_tiled_pass.cpp`. Uma imagem só é juntada depois que outra igual passou
  pelo caminho normal e cumpriu tudo: faixas em linhas contínuas de um alvo só, mesma
  quantidade de desenhos em cada faixa, cópia final que limpa a faixa inteira, 1ª faixa
  limpa por um desenho próprio, nenhum estado que só exista numa faixa.
- **Limpezas no meio da imagem** são um desenho por faixa. As três são feitas na 1ª, no
  ponto certo da ordem, cada uma nas linhas da sua faixa.
- **Se algo fugir do previsto** num quadro já juntado, ele pode sair errado uma vez; o log
  avisa, e a imagem volta ao caminho normal por 64 quadros, depois 256, 1024...
- **Diferença de resultado:** a 1ª faixa sai idêntica bit a bit. Nas outras muda
  menos de 1 pixel em cada 7 mil, quase sempre de leve e em borda de objeto: antes a
  posição era arredondada já deslocada para a faixa, agora na imagem inteira (T-032).
- **O que entra:** Direct3D 12, cor 8_8_8_8 e profundidade D24S8, com o resolve direto
  (D-024) ligado — é o que o jogo usa. No Vulkan nada muda.
- **Volta ao comportamento anterior:** `merge_tiled_draws = false` em `[gpu.xenos]`.

## D-027 — Limpeza de profundidade sem cópia entre alvos (2026-12-23)

A profundidade é limpa num alvo e desenhada em outro, com outro formato de amostras, no
mesmo lugar da EDRAM. O SDK copiava a imagem limpa de um para o outro: 1,4 ms por quadro
na selva, na placa integrada, para copiar um valor só.

- **O que muda:** o SDK lembra quais pedaços da EDRAM a última limpeza deixou com um valor
  único. Em vez de copiar um deles, limpa o destino com o mesmo valor
  (`ClearDepthStencilView`), o que ainda deixa a compressão de profundidade da placa ligada.
- **Quadriláteros também contam:** a limpeza que dispensa a cópia prévia (D-023) só era
  reconhecida quando feita com a lista de retângulos do Direct3D. Efeitos de tela inteira
  do jogo usam um quadrilátero comum; agora ele também é reconhecido, se cobrir a área
  toda, virado para o lado que não é descartado.
- **O que entra:** Direct3D 12, caminho de alvos do PC (o padrão).

## D-028 — Texturas carregadas direto (2026-12-23)

O que o jogo desenha e depois lê como textura (sombras, brilho, a própria imagem) fica na
memória em blocos do console. O SDK convertia isso para um buffer e copiava o buffer para a
textura. A cópia era ~1 ms dos 1,7 ms gastos com texturas por quadro.

- **O que muda:** o shader que converte escreve direto na textura do PC
  (`texture_load_direct.cs.hlsl`).
- **O que entra:** texturas 2D em blocos, de 32 bits por pixel, sem níveis menores: cor
  8_8_8_8 e profundidade 24_8, em qualquer resolução interna. O resto continua no caminho
  antigo.
- **Volta ao comportamento anterior:** `load_textures_directly = false` em `[gpu.xenos]`.

## D-029 — Shaders de vértice mais leves (2026-12-23)

Continuação da D-022, que só mexeu nos de pixel. No console, zero vezes infinito é zero; no
PC é um valor inválido. Para imitar isso, cada multiplicação dos shaders de vértice vinha
com um teste nos dois operandos, e cada leitura de vértice decidia na hora, por vértice, a
ordem dos bytes. O maior shader da selva caiu de 1462 para 971 instruções, e os pequenos,
de ~250 para ~160.

- **Multiplicação comum.** Só divergiria com infinito ou valor inválido na conta. As
  operações que poderiam produzi-los (inverso, raiz, logaritmo, exponencial) já saem com
  resultado finito, com a mesma precisão reduzida do console que tinham antes. Fora disso a
  conta é a mesma; o que muda na imagem são pixels soltos, poucos por bilhão (T-036).
- **Posições continuam repetíveis.** O jogo desenha a cena duas vezes, uma só para a
  profundidade, com shaders diferentes, e as posições precisam bater. O shader proíbe o
  driver de juntar multiplicação com soma, então a mesma conta dá o mesmo valor nos dois.
- **Leitura de vértices.** A ordem dos bytes e a origem dos dados são as mesmas no desenho
  inteiro. Quando são as comuns, entra uma versão do shader sem essas escolhas.
- **Volta ao comportamento anterior:** `exact_vertex_shader_math = true` em `[gpu.xenos]`
  (só a multiplicação).

## D-030 — Tamanho das texturas calculado fora do shader (2026-12-23)

Ler uma textura com deslocamento de meio pixel, o que quase toda leitura do jogo faz, exige
dividir por largura e altura. O shader tirava as duas medidas da descrição da textura e
fazia duas divisões por leitura, em cada pixel: 27 divisões no maior shader da selva.

- **O que muda:** a CPU calcula 1/largura e 1/altura uma vez por desenho e entrega prontos.
  No shader sobra uma multiplicação com soma. O maior caiu de 649 para 577 instruções.
- **Acima de 1x** o valor já vem dividido pela resolução interna quando a textura tem essa
  resolução; antes o shader decidia isso em cada leitura.
- **O que entra:** leituras de textura 2D em que os dois eixos têm deslocamento. As outras
  continuam como eram.
- **Diferença de resultado:** só o arredondamento da última casa (multiplicar pelo inverso em
  vez de dividir).

## D-031 — Cópias que nada lê (2026-12-23)

Em cada quadro o jogo copia para a memória a profundidade da cena e, duas vezes, a imagem
final. Nas 11 missões e bases observadas, nada lia a profundidade nem a primeira das duas
imagens antes de a cópia seguinte passar por cima. No console isso é quase de graça; na placa
integrada custava 1 ms por quadro em 1× e 5 ms em 2×.

- **O que muda:** toda leitura da memória pela placa passa por um ponto só do SDK, então dá
  para saber se uma cópia foi lida. Depois de 60 cópias seguidas sem leitura no mesmo lugar, a
  próxima é pulada, e o necessário para fazê-la fica guardado (`resolve_usage.h`).
- **Se algo ler,** a cópia é feita naquele momento, antes da leitura. Se a imagem de origem for
  mudar antes disso, a cópia é feita antes da mudança. Nos dois casos o conteúdo é o mesmo de
  sempre.
- **A exceção é a profundidade da cena:** o jogo sempre desenha por cima dela depois de copiar, e
  copiar antes disso seria não ganhar nada. Por isso uma em cada 16 cópias dela é feita mesmo
  assim. Se um efeito passar a lê-la, o primeiro quadro usa uma profundidade de até 15 quadros
  atrás; do segundo em diante, a certa. O log avisa ("is some frames old"), e cada engano
  multiplica por 8 o número de cópias sem leitura exigido antes de pular de novo.
- **Primeira versão, descartada:** fazia a cópia atrasada da profundidade no fim da cena. A
  comparação mostrou 97% dos pixels errados, porque o jogo cobre a tela com um retângulo antes
  disso.
- **O que entra:** Direct3D 12, com o resolve direto (D-024) e sem a leitura das cópias pela CPU
  (`readback_resolve`, desligada por padrão).
- **Volta ao comportamento anterior:** `skip_unread_resolves = false` em `[gpu.xenos]`.

## D-032 — Tentativas de otimização que não renderam (2026-12-23)

Ficam registradas para não serem refeitas. Todas davam imagem correta e foram descartadas por
não ganharem nada que a medição separe do ruído (selva, 1×, placa integrada, 62 FPS):

| Tentativa | Resultado | Por quê |
|---|---|---|
| Tirar o laço que envolve cada shader traduzido quando ele não tem desvios | +0,9%, dentro da variação; −0,2% em 2× | o driver já desfaz um laço que roda uma vez |
| Escolher o teste e a máscara de transparência por desenho, não por pixel | +0,7%, dentro da variação | a escolha vem de uma constante e custa quase nada |
| Mandar ao shader de pixel só os valores interpolados que ele lê | 0% | o driver já descarta os que não são lidos |

A lição: o que o driver consegue ver sozinho ele já faz. Rendeu tirar o que ele não pode saber:
regras de aritmética do console, passagens repetidas e cópias inúteis.

## D-033 — Amostras por pixel da cena como opção (2026-12-23)

O jogo desenha a cena com 4 amostras por pixel (MSAA) para suavizar as bordas. Em resolução
interna 2× isso dá 16 amostras por pixel original, bem mais do que se consegue ver.

- **O que muda:** `scene_msaa_samples` em `[gpu.xenos]`, com 4 (padrão, igual ao console), 2 ou 1.
  Na tela de configurações, "Suavização da cena (MSAA)".
- **O padrão não muda:** é uma escolha de qualidade, e o port não piora a imagem sozinho.
- **Quando usar:** em 2× ou 3× a diferença quase não aparece. Em 1× as bordas ficam
  serrilhadas e a vegetação ganha um pontilhado, porque o jogo usa as amostras para fazer
  transparência.
- **Onde entra:** só nos alvos da imagem inteira que o D-026 cria. Fora dele (os primeiros
  quadros de uma cena, ou `merge_tiled_draws = false`) continuam 4 amostras. É o que deixa a
  mudança pequena: esses alvos não dividem memória com nenhum outro, então nada precisa
  converter de um número de amostras para o outro.
- **Cópias para a memória:** o shader ganhou versões para 1 e 2 amostras. As de 4 amostras
  continuam idênticas byte a byte.

## D-034 — Contas mais leves nos shaders de pixel (2026-12-23)

Continuação do D-022, com três contas que tinham ficado na forma do console:

- **Multiplicar pelo resultado anterior** (`muls_prev`) ainda testava cada operando contra zero.
  Agora é uma multiplicação comum, como as outras desde o D-022 e o D-028.
- **Inverso da raiz quadrada** era uma raiz seguida de uma divisão, as duas na unidade lenta da
  placa. Agora é uma operação só. O operando fica limitado ao menor número positivo, em vez de o
  resultado ser limitado ao maior: zero e negativos continuam dando um valor finito.
- **O driver pode juntar multiplicação e soma** nos shaders de pixel que não escrevem
  profundidade. Nos de vértice continua proibido: ali o mesmo cálculo de posição tem que dar o
  mesmo resultado em shaders diferentes.
- **Diferença de resultado:** arredondamento, quase sempre de 1 nível em 255, em 49 mil de 31
  bilhões de pixels (T-044).
- **Volta ao comportamento anterior:** `exact_pixel_shader_math = true` e
  `exact_vertex_shader_math = true` em `[gpu.xenos]`.

**Medidas e deixadas de fora:** não repetir o teste de transparência que o shader já fez rendeu
cerca de 1% em 2×, dentro da variação. Sombrear blocos de 2×2 pixels de uma vez (VRS) rendeu mais
9% em 2×, mas perde detalhe das texturas: só entraria como opção.

## D-035 — Resolução interna 1,5× (Full HD) (2026-12-23)

O SDK só aceita escalas inteiras: 1× (720p), 2× (1440p) e 3× (4K). Faltava 1080p, a resolução da
maioria dos monitores e um meio-termo de custo entre 1× e 2×.

- **Como funciona:** a escala continua 2×2 para o endereço de tudo na memória, mas só 3 de cada 4
  pixels de cada eixo são desenhados. O quarto pixel fica sem uso. Assim nenhuma conta de
  endereço precisa aceitar fração, e são desenhados 56% dos pixels do 2×.
- **O que muda no SDK:** o tamanho dos alvos, a área de desenho, os recortes, as limpezas, as cópias
  para a memória e a carga das texturas passam a usar a escala desenhada. Um bloco da memória
  de vídeo do console (80×16 pixels) vira 120×24, sem fração. Medidas ímpares arredondam para cima.
- **Shaders novos:** só as versões 1,5× da cópia e da carga direta. As que já existiam continuam
  idênticas byte a byte.
- **O que exige:** Direct3D 12, resolve direto (D-024) e texturas carregadas direto (D-028). Sem um
  deles o log avisa e o jogo roda em 2×.
- **O que não faz:** as cópias e leituras que os caminhos diretos não cobrem são puladas com um erro
  no log (P-008). Em 5 das 15 missões e bases acontece uma vez, logo depois da carga.
- **Ligar:** "Resolução interna: 1,5x" na tela de configurações, ou `resolution_scale_x = 2` e
  `resolution_scale_y = 2` em `[gpu]` com `resolution_scale_three_quarters = true` em
  `[gpu.xenos]`.
- **Alternativa descartada:** aceitar 1,5 como escala de verdade em todo o SDK. Mexeria no endereço
  de cada pixel na memória, em cerca de 90 lugares, com fração no meio de um pixel do console.

## D-036 — Respostas dos menus em Flash entregues pela thread do jogo (2026-12-23)

Defeito do próprio jogo, o mesmo nos dois sintomas (P-006 e P-009). O menu em Flash roda na thread
de desenho 2D e responde ao jogo por duas listas, uma de nomes e outra de argumentos, sem trava.
A thread do jogo olha o primeiro item a cada quadro e, no fim, retira o primeiro **tenha lido ou
não**. Uma resposta que chega nesse intervalo é apagada sem ser lida: o menu já se fechou, o jogo
segue esperando, e a pausa nunca termina. O intervalo dura microssegundos, por isso era raro. Se o
console escapava disso pelo ritmo das threads, não dá para saber daqui.

- **O que muda:** a resposta espera inteira, nome e argumento juntos, numa fila com trava
  (`src/genrex_menu_replies.h`). A thread do jogo a entrega logo antes de ler, pela função original
  do jogo. As listas passam a ser usadas por uma thread só.
- **Onde entra:** nos quatro ouvintes com listas (REVERSE_ENGINEERING § "Pausa e menus em Flash"),
  que cobrem pausa, opções, evolução, avisos, "Press START", menu principal e troca de poder.
- **Leitor dentro de leitor:** alguns menus chamam o leitor da classe-mãe no meio da leitura. Só o
  de fora recebe respostas; senão a mãe descartaria uma que o menu ainda não viu.
- **Menu novo no endereço de um antigo:** o construtor esvazia a fila daquele endereço.
- **Alternativas descartadas:** só pular a leitura quando a lista está vazia resolveria a perda, mas
  não a leitura do nome sem o argumento nem a lista realocada durante a leitura. Uma trava em volta
  das funções originais ficaria presa durante chamadas do jogo, com risco de travar as duas threads.

## D-037 — Memória lida pela placa depois de liberada (2026-12-23)

Defeito do SDK, visto no P-010. Para não copiar texturas à toa, o SDK guarda na placa o que já leu e
protege essas páginas contra escrita: quando o jogo escreve, a proteção avisa e a cópia é descartada.
Uma página **liberada** não tem como ser protegida. Se a placa ainda a lê, por causa de um desenho que
estava na fila, a cópia fica marcada como válida sem vigia nenhuma. O jogo então recebe a mesma
memória de volta, escreve nela, e ninguém avisa: a placa segue com a imagem velha.

- **O que muda** (`patches/rexglue-sdk/0014`): a página lida nessa situação fica marcada, e a próxima
  alocação dela avisa que o conteúdo é novo. Sem página marcada, a alocação não faz nada a mais.
- **Só memória que estava livre:** uma segunda alocação sobre memória em uso não avisa, para não
  descartar o que a placa desenhou ali.
- **Alternativa descartada:** avisar em toda alocação, sem marcar. Funcionou no jogo, mas a alocação
  passaria a esperar uma trava que a liberação segura, e um teste do SDK garante que ela não espera.
- **Só afeta texturas:** a geometria não depende disso, porque o SDK já a relê inteira a cada quadro
  (`gpu.xenos.clear_memory_page_state`, ligado por padrão). Uma textura só é relida com aviso.
- **Fora do alcance:** uma página que o jogo só pode ler, e que depois passa a poder escrever, tem uma
  falha parecida no código do SDK. Nenhum caso visto no jogo, então ficou como está.
