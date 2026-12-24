# Relatório de testes

Só entra aqui o que foi executado, com data, comando e resultado real.

## 2026-12-13 — Fase 0

### T-001 Parser de XEX/ISO (`scripts/inspect_game.py`)
- Comando: `py -3.13 -I -m unittest discover -s tests -v`
- Resultado: **3/3 ok** (XEX2 sintético com execution info, libs estáticas,
  imports e security info; rejeição de arquivo não-XEX; detecção de GDFX XGD2).
- Limite: ainda **não** testado com o `default.xex` real (B-001).

### T-002 Checagem de ambiente (`scripts/check-env.ps1`)
- Resultado: código 1 — 4 itens obrigatórios faltando:
  VS 2026 + MSVC, Clang ≥ 22, Windows SDK (B-002) e `assets/default.xex` (B-001).
- OK: CMake 4.5.1, Ninja 1.13.2, Ghidra 12.2, Git 2.47.1, Java 23.0.1,
  Python 3.13.3, submódulo ReXGlue `v0.14.0`, Xenia Canary presente,
  64 GB livres.

### T-003 Toolchain portátil (`scripts/setup-toolchain.ps1`)
- Resultado: CMake, Ninja, Ghidra e XEXLoaderWV baixados e com SHA-256
  conferido contra o `digest` das releases oficiais; `cmake --version` e
  `ninja --version` executam.

### T-004 CLIs dos agentes
- `codex-cli 0.173.0` e `agy 1.5.22` respondem; autenticados (as duas tarefas
  headless AR-001 e AR-002 terminaram com código 0). `agy usage`: Gemini 97%
  da cota semanal; Claude/GPT 100%.

### T-005 Verificação de pacotes (`scripts/scan-game-archive.ps1`)
- Autoteste com pacotes sintéticos (nada do jogo): 7z cifrado com senha
  certa → **APROVADO**; senha errada → reprovado na listagem; "textura.bin"
  com cabeçalho `MZ` → reprovado na assinatura real; `fatura.pdf.exe` →
  reprovado por extensão dupla. Defender (assinaturas 1.465.67.0) rodou nas
  duas etapas.
- `inspect_game.py`: 5/5 testes (2 novos: vetores conhecidos de CRC32/MD5/SHA-1
  para "abc"; comparação com o Redump nos três vereditos).

### T-006 Checagem de ambiente após o VS (`scripts/check-env.ps1`)
- Resultado: código 1 só por `assets/default.xex` (B-001). `[ok]` em VS 2026 +
  MSVC x64 (`...\18\BuildTools`), **Clang 22.1.3**, Windows SDK 10.0.26100.0.
  49,6 GB livres.

### T-007 Build do ReXGlue SDK v0.14.0 (`scripts/build-sdk.ps1`)
- `cmake --preset win-amd64` + `--target install` em Release, Debug e
  RelWithDebInfo: **0 erros** em cada (1121/1119/1119 passos, 2 warnings
  cada), 2,6 / 2,5 / 3,2 min com 12 jobs. Instalado em
  `third_party/rexglue-sdk/out/install/win-amd64` (23 binários, 749 headers,
  `rexglueTargets-{release,debug,relwithdebinfo}.cmake`).
- `rexglue --version` → `0.14.0`.
- Efeito colateral do install do SDK: registra `rexglue` no registro de
  pacotes do CMake do usuário (HKCU\Software\Kitware\CMake\Packages).

### T-008 Testes do próprio SDK (`build-sdk.ps1 -Config Release -Target rextest_check_all`)
- Resultado: **2738/2740 passaram** (ctest, Release, 7,8 min).
- Falharam 2, ambos `[hid][sdl3]`: "a pad read returns the state of the poll
  it makes" e "a press and release between two reads is a press"
  (`tests/unit/hid/sdl3_input_test.cpp:135` e `:178`):
  `REQUIRE(devices.size() == 1)` com `3 == 1`.
- Causa: o teste cria um controle virtual e espera ser o único; esta máquina
  tem **2 "Controlador XBOX 360 para Windows"** conectados (Get-PnpDevice),
  que o SDL também enumera. É dependência do ambiente, não defeito do SDK.
  Para confirmar sem os controles: desconectá-los e rodar
  `ctest -C Release -R sdl3` em `out/build/win-amd64`.

### T-009 Testes próprios em Python (`py -3.13 -I -m unittest discover -s tests`)
- **11/11 ok.** Novos: `test_synthetic_gdfx_layout` (ISO GDFX sintética com
  descritor no setor 32 e árvore de diretórios lida de volta igual à de
  origem) e `test_codegen_errors.py` (5 casos: relatório no formato de
  `analyze.cpp`/`phase_validate.cpp` com prefixo do logger; só alvos de `bl`
  "has a target in no function" viram entrada automática; `b`, millicode e
  "has no CallEdge" vão para revisão; o último relatório do log vale; `--apply`
  gera TOML válido e é idempotente; chave hex sem `0x` conta como existente).

### T-010 Preparação de assets (`tests/test_prepare_assets.ps1`)
- Integração com o **`rexglue vfs dump` real do SDK** e ISOs sintéticas
  (`tests/synthetic.py`, nada do jogo): **11/11 verificações ok** —
  ISO com Title ID `415608AD` → saída 0, `default.xex` e `media/` extraídos,
  `media/big.bin` byte a byte igual; Title ID diferente → saída 2; destino já
  ocupado → saída 1 sem tocar no arquivo existente; pasta já extraída → cópia
  com saída 0. Logs do teste vão para pasta temporária (`GENREX_LOG_ROOT`).
- Também: `rexglue vfs dump` na fixture do SDK
  (`tests/fixtures/filesystem/gdfx.iso`): 5 nós, 3 arquivos extraídos.

### T-011 `rexglue init` com XEX sintético (pasta temporária)
- O `init` aceita o XEX sintético (lê só o cabeçalho) e gera `CMakeLists.txt`,
  `CMakePresets.json`, `genrex_manifest.toml`, `src/main.cpp`,
  `src/genrex_hooks.cpp`. Fora do repositório ele **não** grava `REXSDK_DIR`
  (só sugere `-DREXSDK_DIR=...`), confirmando a regra de
  `init_command.cpp:223-231`: dentro do repositório, com o `rexglue.exe` do
  build do submódulo, o caminho relativo `third_party/rexglue-sdk` entra nos
  presets (D-002).
- A edição de `[entrypoint].includes = []` → `["config/functions.toml"]` feita
  por `init-project.ps1` foi aplicada ao manifesto gerado e conferida.

### T-012 Sessão de referência no Xenia (`scripts/run-xenia-baseline.ps1`)
- Teste de fumaça com XEX sintético, `--headless=true`, limite de 15 s: log
  gravado na pasta da sessão, `content_root`/`cache_root` desviados para
  `saves/xenia/`, `xenia-canary.config.toml` do usuário com o mesmo SHA-256
  antes e depois. O resumo ignora o despejo de configuração do início do log.

### T-013 Ghidra headless (`scripts/ghidra-analyze.ps1`)
- JDK 25 portátil + Ghidra 12.2 + XEXLoaderWV, projeto em pasta temporária.
- PE pequeno conhecido (`tools/7zr/7zr.exe`): o XEXLoaderWV checa a assinatura e
  recusa, o loader PE assume; análise completa e `ExportProgramInfo.java` exportou
  **4343 funções e 763 strings em 0,7 min** (`functions.csv`, `blocks.csv`,
  `strings.tsv`).
- XEX2 sintético: o Ghidra escolhe "XEX Loader by Warranty Voider" com
  `PowerPC:BE:64:A2ALT-32addr`; a carga falha depois (o sintético não tem o
  cabeçalho de formato/imagem PE), e o script devolve falha (saída 1) porque
  `functions.csv` não foi gerado — comportamento esperado.
- `codegen_errors.py` com `functions.csv`: teste novo
  `test_ghidra_resolves_b_targets` (função aninhada → vence a menor; endereço
  fora de função → nenhum; nada é escrito sem `--apply-ghidra`). Python: **12/12**.

### T-014 Verificação e preparação da cópia do jogo (2026-12-13)
- `scan-game-archive.ps1` no pacote compactado do jogo,
  Defender 1.465.80.0: pacote sem ameaças; listagem sem caminho perigoso,
  link ou extensão dupla; `7z t` "Everything is Ok" (181 arquivos,
  3.922.301.113 bytes); extração isolada em `C:\GenRexGame\extract`;
  assinatura real de cada arquivo: XEX2, FSB4, BIKi, DDS, PIRS, dados — nenhum
  PE/LNK/script; Defender na pasta extraída sem ameaças. **APROVADO**
  (`logs/scan/scan-20261213-134014.md`).
- `prepare-assets.ps1 -Source <pasta do jogo>`: 178 arquivos copiados
  (robocopy sem falhas), `default.xex` conferido (Title ID `415608AD`, Media ID
  `5C2E8DF3`, versão 0.0.0.2, entry `0x824499B8`), inventário SHA-256
  `logs/assets/files-20261213-134142.csv`. Saída 0.
- `check-env.ps1`: pronto (código 0); só aviso de disco (38,6 GB livres).

### T-015 Referência no Xenia Canary — boot até a tela de título (2026-12-13)
- Xenia Canary `canary_experimental@29311ddcd`, D3D12 (RTX 4060 Ti), XAudio2,
  `assets/default.xex`, saves/cache em `saves/xenia/`.
- Sessões `20261213-134320` e `20261213-134517` (script, 90 e 150 s): o log
  parou em "Host cache root", antes de "Setup: Initializing Memory" — o
  emulador não chegou a iniciar. Ocorreu enquanto o proprietário estava
  ausente (hipótese: sessão do Windows bloqueada/tela desligada; não
  reproduzido de propósito).
- Sessão `manual-20261213-153710` (mesmos argumentos, iniciada à mão) e
  `20261213-153920` (script, 75 s): título "[415608AD v0.0.0.2] Generator Rex",
  tela de créditos de middleware (Scaleform, Bink, FMOD, PhysX), logos em Bink
  e tela "Press START to continue" (capturas no histórico da sessão). Log: 7
  erros `Invalid upload range for GPU` (6 únicos), 3 avisos, nenhum crash.
- Importações não implementadas no Xenia: 36 (28 XAM + 8 kernel), listadas em
  `docs/REVERSE_ENGINEERING.md`. `run-xenia-baseline.ps1` agora extrai essa
  lista (`imports_unimplemented_in_xenia`) e avisa quando o emulador não iniciou;
  regex conferida no log da sessão `20261213-153920` (36 nomes).
- Configuração do usuário do Xenia: mesmo SHA-256 antes e depois.
- Não testado ainda: menu e gameplay (a entrada de teclado em segundo plano
  foi bloqueada porque o proprietário estava digitando — não disputei o
  teclado).

### T-016 Codegen e primeiro build (2026-12-13)
- `init-project.ps1`: projeto `genrex`, REXSDK_DIR do submódulo, 44 conquistas.
- `codegen.ps1 -Apply`: sem erros de validação na 1ª rodada, 122.500 funções,
  254 arquivos `.cpp` (275 MB) em ~20 s.
- 1º build Debug parou em `genrex_recomp.242.cpp`: `goto` para rótulos fora de
  `sub_824D6108` (tabela de salto com entrada falsa — D-014). Corrigido com
  `config/switch_tables.toml`; `check_generated.py` confirmou 0 gotos quebrados
  nas 122.500 funções (antes: 1 função). Build Debug ok: `genrex.exe` 97 MB,
  0 erros, 65 avisos (SDK).
- Testes próprios: Python 18/18; C++ (analisador do roteiro) ok.

### T-017 Execução nativa: boot → menu → 1ª fase (2026-12-13)
- `run-game.ps1 -Config Debug`, D3D12 (RTX 4060 Ti), SDL3 áudio/entrada.
- Sem roteiro (90 s): logos, título; sem crash.
- Com `-InputScript tests/input/title_start.txt` (controle virtual, D-015):
  logos em Bink (CN Interactive ~10 s, Virtuos ~17 s), aviso de auto-save
  (~25 s), título (~33 s). START em 36 s chegou antes de a tela aceitar
  entrada; START em 40 s abriu o menu (New Game / Continue / Options /
  Credits); A em 50 s (Continue) → tela de carregamento com dica → aos ~65 s
  gameplay da 1ª fase (queda livre, tutorial do analógico). Encerrado pelo
  limite de 90 s, sem crash. Capturas em
  `logs/run/20261213-160919-Debug/*.jpg`.
- Log: nenhum `unimplemented:` do SDK, nenhum erro de CPU/kernel; 8 avisos de
  fetch constant inválida (P-001), 1 erro de montagem de caminho de depuração
  (P-002).

### T-018 Áudio medido (2026-12-13)
- `out/tools/audio_peak.exe` (Core Audio, sessão do processo) durante 75 s de
  boot → menu → gameplay (Debug): som de 10 s em diante, pico 0,65–1,01, 110 de
  148 amostras com som. Pico > 1,0 indica clipping ocasional (a observar).

### T-019 Build otimizado, cutscene, saves e conquistas (2026-12-13)
- RelWithDebInfo: título em ~22 s (Debug: ~33 s). New Game com pasta de saves
  vazia → carregamento com ícone de auto-save → cutscene de abertura em Bink
  inteira → transição sozinha para a queda livre.
- Saves: o "Continue" aparece na sessão seguinte e carrega o checkpoint — o
  save gravado sobrevive ao fechamento do jogo.
- Morte e reinício: tela "CONTINUE" (Restart / Quit Game); Restart volta ao
  checkpoint com a vida cheia.
- Conquista desbloqueada na queda livre: "Threading The Needle (15G)",
  notificação do SDK na tela.
- O desligamento do PC no meio do build deixou 12 `.obj` zerados
  (`genrex_recomp.27–38`, link com símbolos indefinidos); apagados e refeitos.
  O projeto do Ghidra também teve o `.prp` zerado; reconstruído a partir de um
  projeto modelo (mesmo FILE_ID), sem refazer a análise.

### T-020 Ritmo e Release (2026-12-13)
- Driver "script" registra leituras de controle por segundo (o jogo lê uma vez
  por quadro; a 5% de velocidade as leituras caem junto, então seguem o laço do
  jogo). Primeira versão de `tests/input/perf_skydive.txt` (START em 26/30 s):
  RelWithDebInfo e Release ficaram na tela de título (o título aparece em ~22 s,
  mas só aceita START mais tarde) — 60,0/s ali, sem crash. Roteiro corrigido
  (START em 30/35/40 s, A em 45 s): Release (`-O` máximo, 69,5 MB) abriu o menu
  aos 40 s (leitura de `Revision.ini` no log), Continue, gameplay confirmado por
  screenshot aos ~80 s; 59,2–60,0 leituras/s do menu ao fim (140 s), sem crash,
  sem chamada não implementada.
- P-001 (fetch constant inválida): tela de middleware sem a opção é idêntica à
  do Xenia com a opção ligada — sem efeito visível no boot.

### T-021 Menus e fase 1 (2026-12-13, Release, controle ao vivo)
- Options: aba Game (Controls Layout, Storage Device), aba Sound (efeitos,
  música, voz), LB/RB trocam abas, B volta. Controls Layout mostra o mapa do
  controle (LB bloquear/desviar, LT troca rápida de build, A pular, X ataque
  leve/variado, Y pesado, B usar, START pausa, BACK menu de evolução, direcional
  Smack Hands/BFS/troca de Omega, clique do analógico Slam Cannon).
- Credits: rolam sobre o cenário da Providence. Capturas em
  `logs/run/20261213-190212-Release/*.jpg`.
- Queda livre jogada em câmera lenta (0,15–0,4): trecho dos destroços
  atravessado ficando na borda; no trecho do Boogie Pack as minas perseguem o
  Rex e explodem perto mesmo no canto — não passei dele jogando por screenshot
  (limite do método, não defeito observado: o jogo responde, conta dano, mata
  e volta ao checkpoint normalmente).

### T-022 Resistência de 40 min (2026-12-13, Release)
- `tests/input/soak_credits.txt` (menu → Credits, que ficam rolando em loop) +
  `scripts/sample-memory.ps1` a cada 30 s; `logs/soak-credits-20261213-190429.csv`.
- 2400 s sem crash, sem chamada não implementada; 60,0 leituras de controle/s
  em 236 de 239 medições (2× 59,9, 1× 54,0 no boot).
- Memória privada 1090,7 MB (t=61 s) → 1096,5 MB (t=2372 s): +6 MB em 38 min,
  platô — sem vazamento visível. Working set 452–487 MB, handles 1198–1295,
  threads 62–68.
- Limite: o loop dos créditos exercita vídeo de fundo, Scaleform e áudio, não
  gameplay; resistência em fase fica para o playtest.

### T-023 Crash do render depois de lutas: causa e correção (2026-12-13, Release)
- Crash reports simbolizados com `scripts/symbolize_crash.py` (tabela
  guest→host do próprio exe): 3 crashes do playtest na mesma thread e no mesmo
  laço de render (`sub_82609E68 → sub_82315030 → sub_82FE0220 → sub_82FE00A8`).
- Hooks de diagnóstico, roteiro `tests/input/perf_skydive.txt`, save de teste:
  bloco do gerenciador de conquistas com +0x68 = 0x34 na criação; aos ~72 s,
  `DeliverAPCs: normal_routine 00000034` e espera alertável interrompida
  (handle F800007C, chamador 0x82314E2C) — `logs/run/20261213-234434-Release`.
- Com a correção (D-016), mesmo roteiro por 130 s: 0 APC falso, 0 espera
  interrompida, 0 crash (`20261213-234847-Release`). Repetido com as conquistas
  do save apagadas: "Achievement unlocked: 00000001" gravada sem APC nem espera
  interrompida (`20261213-235118-Release`).
- `py -3.13 -I -m unittest discover -s tests`: 22/22 ok (3 novos do
  simbolizador, com PE32+ sintético).
- Limite: o crash em si só aparecia em luta; a confirmação final é o playtest
  com o build corrigido.

### T-024 Dump automático no crash (2026-12-14, Release)
- Comando ao vivo `crash` (lê o endereço guest 0 numa thread do jogo) com
  `run-game.ps1 -Live`: o runtime registrou "unhandled title read of
  0x00000000 ... Main XThread", igual aos crashes reais.
- `MiniDumpWithFullMemory`: 3,8 GB em 9,6 s. Análise das faixas: RAM física do
  guest 4× (visão física + janelas A0/C0/E0), ~1 GB de buffers do host, 300 MB de
  DLLs do driver. Trocado pelo dump seletivo (D-017): **777 MB em ~1 s**, gravado
  antes do relatório (`logs/run/20261214-012636-Release`).
- `scripts/read_crash_dump.py` no dump real: 70 threads, 24 com funções do jogo,
  nomes guest das threads ("Main XThread (00000000)", "XThread1058 (F80000A8)"),
  a thread da falha em `sub_82449B98` (o hook do teste); leitura em < 1 s.
  `--guest 0x4005E960:0x80` mostra o gerenciador de conquistas com o XOVERLAPPED
  zerado (D-016 ativo).
- `py -3.13 -I -m unittest discover -s tests`: 27/27 ok (5 novos do leitor com
  minidump sintético: listas de memória de 32 e 64 bits, call rel32/indireto,
  janela física 0xE0000000).

### T-025 Tela de configurações, FPS e taxa de quadros (2026-12-14, Release)
- Overlay de FPS (hook em `VdSwap`): "60 FPS / 16.7 ms" na queda livre e na
  tela de título, nas configurações padrão.
- `Rex-Recomp.exe` com cliques sintéticos (`PostMessage`): marcar "Mostrar FPS",
  escolher "Janela", Salvar → `genrex.toml` com as chaves novas e `title.game_root`,
  `hid.drivers` e o comentário intactos; JOGAR → `genrex.exe` com as pastas do
  pacote, o launcher fecha, o jogo abre em janela 1280×720 com o contador.
- `tests/run_cpp_tests.ps1`: `test_launcher_config` ok (preserva chaves não
  gerenciadas, ida e volta idêntica, sem chaves repetidas, valores inválidos).
- Resolução interna 2×: queda livre a 60 FPS sem artefatos visíveis.
- Taxa de quadros, roteiro `perf_skydive` com capturas nos mesmos instantes:
  VSync ligado (padrão) = 60 FPS; VSync desligado = 324–425 FPS, com
  `gpu.frame_limit=144` ainda 324 (o limite vale só para a tela); queda livre
  aos 75 s e Boogie Pack aos 100 s nas três rodadas, então o jogo não acelera
  com o FPS. VSync ligado + `gpu.vblank_rate=180.002` (frequência do monitor
  lida do DWM): 180 FPS nas 5 amostras de 40 a 100 s.
- Limite: a vida no Boogie Pack (barra em `0x43F24C78`) caiu 147 → 53 → 9 de
  100 a 120 s a 60 FPS; a 180 o endereço mudou e não houve comparação numérica
  (pela imagem, vida baixa nos mesmos instantes). Acima de 300 FPS o Rex morreu
  mais cedo em duas rodadas — por isso "Sem limite" fica como opção, não padrão.

### T-026 Instalação do zero pelo setup (2026-12-14, 4 rodadas)
- Cada rodada: `git clone --recurse-submodules` numa pasta nova (SDK v0.14.0,
  ~2 min), o jogo em `game\GeneratorRex\` como pasta extraída (links físicos,
  sem custo de disco) e `setup\setup.bat` numa janela visível. Visual Studio
  Build Tools, Git, Python e PowerShell 7 já instalados nesta máquina: a
  instalação deles pelo setup (winget / instalador oficial) não foi exercitada.
- Rodada 1: 11,8 min, sem erro; o `git status` do clone continuou limpo com o
  jogo em `game/`; o jogo do clone abriu na tela de título a 60 FPS, sem crash;
  atalho e ícone criados. Achados: a extração de conquistas/ícone ficava no
  `init-project` (que não roda num clone) — movida para o `prepare-assets`.
- Rodada 2 (com a barra): 9,3 min. Achados: barras do `Expand-Archive` presas
  na tela e acentos quebrados na saída do Python — corrigidos.
- Rodada 3: 9,3 min, barras limpas. Achado: a barra da compilação do jogo
  voltava de 97% para 77% (duas rodadas do Ninja) — corrigido e simulado no log.
- Rodada 4: 8,9 min. Barra sempre subindo e próxima do tempo real: 9% em 1:00,
  35% em 3:01, 58% em 5:02, 82% em 7:03, 94% em 8:24.
- Os 2 avisos do build num clone novo são do SDL3 do SDK (`lld-link` ignorando
  `--version-script` e `--no-undefined`), inofensivos.

### T-027 Setup em outro PC (2026-12-14, relato do proprietário com fotos)
- Windows 11 com Norton, 16 threads, clone novo e jogo em `game/`. Primeira vez
  que o caminho do winget rodou de verdade: o setup perguntou e instalou
  Python 3.13.17 e PowerShell 7.7.1 (hash conferido pelo winget).
- Ao reabrir o `setup.ps1` no PowerShell 7, o Norton o bloqueou como
  "IDP.Generic" (detecção por comportamento). Liberado o arquivo, o setup seguiu.
- O SDK compilou e instalou em 2,5 min; o `rexglue.exe --version` saiu com
  `-1058471934` = `0xC0E90002` (`STATUS_SYSTEM_INTEGRITY_POLICY_VIOLATION`, por
  `certutil -error`): o Windows recusou o executável recém-compilado —
  Controle Inteligente de Aplicativos ligado. O setup mostrou só o código, e a
  conferência informativa de versão decidia o resultado da etapa.
- Correções (D-020): o setup confere o recurso antes de começar e para com a
  explicação; o `build-sdk` dá erro claro quando o `rexglue.exe` não roda; o
  `setup.bat` usa `RemoteSigned` em vez de `Bypass` e avisa quem baixou o ZIP;
  `docs/INSTALL.md` ganhou "Problemas comuns".

### T-028 Shaders de pixel mais leves (2026-12-23, Release, janela invisível)
- **Medição** (`scripts/bench.ps1`, queda livre de 65 a 95 s, VSync desligado, placa
  integrada do Ryzen 5 7600, 3 rodadas intercaladas): antes 26,0 / 26,5 / 26,4 FPS;
  depois 37,0 / 36,9 / 37,2 FPS — média 26,3 → 37,0 (**+41%**). Quadro mediano de
  38,0 para 27,0 ms; p95 de 52,6 para 40,0 ms.
- **Imagem:** modo exato e modo novo lado a lado no mesmo trecho, sem diferença
  visível. Build de verificação que pinta de magenta todo pixel em que a
  multiplicação comum difere da do console: nenhum em mais de 18 capturas (abertura,
  carregamento, queda livre). O mesmo build mostrou NaN legítimo num dos destroços,
  que sai igual nos dois modos porque min/max continuam com a regra do console.
- **Resistência** (`tests/input/new_soak.ps1`, 20 min em jogo na placa integrada):
  1.265 s até o limite de tempo, sem crash, sem chamada não implementada e sem erro
  novo no log. O roteiro passou da queda livre e do Boogie Pack e chegou sozinho à
  área do deserto (cutscene, luta e exploração), com imagem e sombras corretas nas
  20 capturas. Memória privada: 1.348 MB estável na queda livre, 1.655 MB depois de
  carregar o deserto e estável nos 6 minutos finais. Mediana de 33 FPS (VSync desligado).
- **Placa dedicada** (RTX 4060 Ti): 105 s com VSync, 60 FPS constantes, sem crash, imagem
  correta em 4 capturas.
- `tests/test_sdk_patches.ps1`: 12/12. Testes Python 27/27, C++, extração e
  argumentos: ok.

### T-029 Limpezas sem cópia prévia (2026-12-23, Release, janela invisível)
- **Medição** (mesmo roteiro da T-028, 2 rodadas intercaladas, placa integrada):
  versão anterior 37,4 / 37,3 FPS; nova 43,8 / 44,1 FPS — média 37,3 → 44,0
  (**+18%**; +67% sobre a versão de antes da T-028). Quadro mediano de 26,8 para
  22,8 ms; p95 de 40,1 para 32,3 ms.
- **Imagem:** build de verificação que, antes de cada limpeza, enche a área
  dispensada de magenta (cor) e de valores errados (profundidade e estêncil):
  nada disso aparece em 13 capturas da abertura ao Boogie Pack. Só as 5 limpezas
  esperadas do quadro entram na regra.
- **Resistência:** 21 min na placa integrada sem crash nem erro novo, memória
  estável em 1372 MB. Vale pouco como teste de jogo: o roteiro voltou à tela de
  título e passou nela a maior parte do tempo. O roteiro foi corrigido e a
  resistência que conta é a da T-030, que inclui esta mudança.

### T-030 Resolve direto para a memória (2026-12-23, Release, janela invisível)
- **Medição** (roteiro da T-028, 2 rodadas intercaladas, placa integrada): versão da
  T-029 43,4 / 44,0 FPS; nova 61,7 / 62,3 FPS — média 43,7 → 62,0 (**+42%**; 2,4× a
  versão de antes da T-028). Quadro mediano de 22,8 para 16,1 ms; p95 de 33,5 para
  23,1 ms.
- **Exatidão:** build de verificação que roda os dois caminhos em cada resolve e
  compara a memória na GPU, palavra por palavra. Em 95 s: cor 16,5 bilhões de
  palavras, profundidade 3,9 bilhões, **0 diferenças**; nenhum resolve do jogo ficou
  no caminho antigo. Na profundidade 4x a comparação imita o erro do shader antigo
  (D-024); sem imitar, 6,4% das palavras diferem, e o certo é o caminho novo.
- **Resistência** (20 min em jogo na placa integrada, sincronia vertical desligada):
  queda livre, Boogie Pack, deserto, lutas e mortes; encerrada pelo limite de tempo,
  sem crash, sem chamada não implementada e sem erro novo no log. 44 a 60 FPS em
  jogo. Memória privada sobe em degraus ao trocar de área (1351 → 1592 MB) e fica
  parada nos últimos 4 min. 30 capturas revisadas, corretas.
- **Placa dedicada** (RTX 4060 Ti, sincronia vertical ligada, 105 s): 60 FPS,
  capturas corretas, sem erro novo no log. Repetido com resolução interna 2× (onde o
  resolve direto não entra, D-024): 60 FPS e imagem equivalente à da versão da T-028.
- **Atualização de quem já instalou:** simulada num clone com só o primeiro patch;
  a sincronização antiga recusava o conjunto novo. Corrigida, com o caso incluído em
  `tests/test_sdk_patches.ps1` (14 verificações, todas passam).

### T-031 Resolve direto em resolução interna maior (2026-12-23, Release, janela invisível)
- **Medição** (selva, `level_2`, resolução interna 2×, placa integrada, 2 rodadas
  intercaladas): 9,6 → 13,1 FPS (**+36%**), quadro mediano de 103 para 77 ms. Em 1× o
  caminho não muda.
- **Exatidão:** build de verificação que roda os dois caminhos em cada resolve e compara
  a memória na GPU, em 2×, 2,5 min na selva e 2,5 min na queda livre: 150 bilhões de
  palavras, **0 diferenças**, nenhum resolve no caminho antigo. Um controle negativo (um
  erro posto de propósito em cada shader) foi acusado nos quatro tipos.

### T-032 As faixas da imagem desenhadas de uma vez (2026-12-23, Release, janela invisível)
- **Medição** (placa integrada, contra a versão da T-030, rodadas intercaladas; as de 2×
  incluem a T-031):

  | Trecho | Antes | Depois | Ganho |
  |---|---|---|---|
  | Selva (`level_2`), 1× | 28,6 FPS | 46,4 FPS | **+62%** |
  | Selva (`level_2`), 2× | 9,5 FPS | 15,6 FPS | **+64%** |
  | Hotel (`level_3`), 1× | 62,3 FPS | 74,5 FPS | +20% |
  | Floresta (`level_7`), 1× | 43,4 FPS | 54,6 FPS | +26% |
  | Base (`hub_1`), 1× | 55,2 FPS | 70,8 FPS | +28% |
  | Queda livre (`action_1`), 1× | 61,4 FPS | 66,4 FPS | +8% |

  Selva: 2 rodadas de cada; as outras, 1. Janela de 20 a 50 s depois da carga da missão.
- **Placa dedicada** (RTX, 2×, sincronia vertical ligada, outro jogo aberto na mesma placa):
  60 FPS na selva por 90 s, imagem correta. É conferência, não medição de ganho.
- **Imagem:** build de verificação que desenha cada quadro pelos dois caminhos e compara
  todas as cópias na GPU. 14 missões em 1×, 100 s cada: 78 bilhões de pixels de cor e 23
  bilhões de profundidade. A 1ª faixa saiu **idêntica bit a bit em todas**. Nas outras
  duas, 0,002% dos pixels de cor mudam (0,013% na pior missão) e 390 mudam mais que
  32/255 — bordas de objeto arredondadas para o pixel vizinho (D-026). Nenhuma diferença
  de estêncil.
- Em 2×, o mesmo em `level_2` e `level_3`: 1ª faixa idêntica, até 0,010% nas outras.
- **Controle negativo:** com uma linha de erro posta de propósito, a mesma comparação acusa
  8 a 10% dos pixels de cor e 29 a 34% dos de profundidade.
- **Nenhum quadro juntado saiu errado** em nenhuma missão (o log avisaria).
- **Lógica:** `tests/cpp/test_tiled_pass.cpp`; 8 defeitos postos de propósito no código,
  os 8 acusados.
- `level_3` e `level_7` limpam o estêncil no meio da imagem, com um desenho por faixa. A
  primeira versão desistia de juntar nesses quadros; a comparação da estrutura dos quadros
  entre missões mostrou o caso antes de publicar.

### T-033 Resistência em todas as missões (2026-12-23, Release, janela invisível)
- `scripts/soak-missions.ps1`, versão da T-032, placa integrada, 1×, sincronia vertical
  desligada: as 15 missões e bases, 3 min de jogo em cada (45 min no total, mais as cargas),
  com andar, lutar, trocar de arma, morrer e recomeçar.
- **15 de 15 abriram e rodaram até o limite de tempo. Nenhum crash, nenhum erro novo no
  log.** O único erro registrado em cada uma é o P-002, inofensivo.
- 75 capturas revisadas: imagem correta em todas.
- FPS não medido aqui: outros testes rodavam na mesma placa. A medição é a da T-032.
- **O que não cobre:** o fim das missões, os chefes e as passagens de uma missão para a
  outra. Isso depende do playtest da campanha.

### T-034 Quatro ganhos: limpezas, texturas, vértices e tamanhos (2026-12-23, Release, janela invisível)
- **Ganho de cada patch**, na selva (`level_2`), 1×, placa integrada, 3 rodadas intercaladas,
  janela de 20 a 50 s depois da carga:

  | Versão | FPS | Quadro (p50) | Ganho somado |
  |---|---|---|---|
  | T-032 | 46,4 | 21,5 ms | — |
  | + limpeza sem cópia (D-027) | 49,2 | 20,2 ms | +6% |
  | + texturas direto (D-028) | 51,5 | 19,3 ms | +11% |
  | + vértices mais leves (D-029) | 61,2 | 16,3 ms | +32% |
  | + tamanho pronto (D-030) | 61,9 | 16,1 ms | **+33%** |

- **Os quatro juntos**, contra a T-032:

  | Trecho | Antes | Depois | Ganho |
  |---|---|---|---|
  | Selva (`level_2`), 2× | 15,6 FPS | 20,9 FPS | **+34%** |
  | Hotel (`level_3`), 1× | 74,8 FPS | 100,1 FPS | +34% |
  | Floresta (`level_7`), 1× | 54,4 FPS | 69,0 FPS | +27% |
  | Base (`hub_1`), 1× | 71,5 FPS | 98,0 FPS | +37% |
  | Queda livre (`action_1`), 1× | 67,0 FPS | 82,3 FPS | +23% |

  Selva em 2×: 2 rodadas; as outras, 1.
- O quarto rende pouco em 1× (+1%, no limite do que a medição separa) e mais em 2×, onde há
  quatro vezes mais pixels: 19,3 → 20,9 FPS (+8%). As duas medidas de 2× são de séries
  diferentes, no mesmo dia.
- **Placa dedicada** (RTX, sincronia vertical ligada, outro jogo aberto): 60 FPS na selva por
  110 s com o cache de shaders vazio e com ele cheio; o pior engasgo foi o mesmo nos dois
  (0,1 s, fora a carga). É conferência, não medição de ganho.

### T-035 Limpezas e texturas: comparação de imagem (2026-12-23)
- **Limpezas (D-027):** build que faz a cópia antiga e confere se o valor único está certo em
  todas as amostras: 13 missões em 1× (mais de 36 bilhões de amostras) e 2 em 2× (7,2 bilhões):
  **0 diferentes**. Nos quadriláteros reconhecidos como cobertura total, pintura do alvo com
  uma cor-sentinela antes do desenho: 138 bilhões de pixels em 1× e 25,6 bilhões em 2×,
  **0 sobraram**.
- **Texturas (D-028):** cada textura carregada pelos dois caminhos e comparada na GPU: 14
  missões em 1× e 2 em 2×, cerca de 260 bilhões de pixels de cor e 32 bilhões de
  profundidade: **0 diferentes**. A maior parte são áreas vazias; em 1×, 23 bilhões de pixels
  de cor e 28 milhões de profundidade tinham conteúdo.
- **Controles negativos,** em 1× e em 2×: valor errado, área maior que a coberta e linha
  deslocada são acusados (de milhões a bilhões de pixels).

### T-036 Shaders de vértice e tamanhos: comparação de imagem (2026-12-23)
- Build que desenha cada quadro duas vezes, com os shaders antigos e com os novos, e compara
  todas as cópias. Vale a 1ª faixa da imagem, onde a posição não muda (nas outras há o
  arredondamento já conhecido, D-026).
- **14 missões em 1×:** 30,4 bilhões de pixels de cor, 12,2 mil diferentes (0,4 por milhão), 8
  deles por mais de 32/255; 10,2 bilhões de profundidade, 201 diferentes. Não são áreas nem
  bordas inteiras: são pixels soltos, a maioria por 1 nível em 255.
- **3 missões em 2×:** 6,1 bilhões de cor, 247 diferentes, nenhum por mais de 32/255; 2,9
  bilhões de profundidade, 122 diferentes.
- **Placa dedicada** (RTX, `level_2`): 12,8 bilhões de cor e 2,3 bilhões de profundidade, **0
  diferentes**.
- **Controles negativos:** um erro de 0,001% nas multiplicações dos vértices muda 31% dos
  pixels de profundidade; tamanho de textura 10% errado muda 164 mil de cor.
- **Correção no meio do caminho:** a primeira versão desta checagem era cega em 2× (comparava a
  memória de 1×, que ali não é escrita) e o primeiro controle negativo não acusou nada (erro
  pequeno demais, numa função rara). As duas coisas foram refeitas; os números acima são da
  versão corrigida.

### T-037 Resistência em todas as missões, versão da T-034 (2026-12-23, Release, janela invisível)
- Como a T-033, com outros roteiros: 15 missões e bases, 3 min de jogo em cada, placa
  integrada, 1×. **15 de 15 até o limite de tempo, nenhum crash, nenhum erro novo no log.**
- 75 capturas revisadas: imagem correta em todas. FPS não medido aqui: outros testes rodavam
  na mesma placa.

### T-038 Cópias que nada lê (2026-12-23, Release, janela invisível)
- **Ganho** do D-031 contra a versão da T-034, placa integrada, 2 rodadas intercaladas de cada,
  janela de 20 a 50 s depois da carga. Em nenhuma cena as rodadas das duas versões se
  sobrepõem:

  | Trecho | Antes | Depois | Ganho |
  |---|---|---|---|
  | Selva (`level_2`), 2× | 20,7 FPS | 23,2 FPS | **+12%** |
  | Selva (`level_2`), 1× | 62,5 FPS | 65,8 FPS | +5% |
  | Floresta (`level_7`), 1× | 66,0 FPS | 69,9 FPS | +6% |
  | Hotel (`level_3`), 1× | 97,8 FPS | 106,4 FPS | +9% |
  | Queda livre (`action_1`), 1× | 83,1 FPS | 90,8 FPS | +9% |
  | Base (`hub_1`), 1× | 99,5 FPS | 107,5 FPS | +8% |

- **Placa dedicada** (RTX, sincronia vertical ligada, outro jogo aberto): 59 a 60 FPS na selva,
  imagem correta. É conferência, não medição de ganho.

### T-039 Cópias que nada lê: comparação de imagem (2026-12-23)
- Build que faz toda cópia pulável do jeito normal, guarda o resultado, enche a memória com um
  valor-sentinela, refaz a cópia pelo caminho atrasado e compara os dois bit a bit.
- **15 missões e bases em 1×:** 253 bilhões de pixels de cor, 21,5 bilhões de profundidade das
  sombras e 22,4 bilhões de profundidade da cena: **0 diferentes**.
- **3 missões em 2×:** 67,7, 11,6 e 8,8 bilhões: **0 diferentes**.
- **Controles negativos** (selva): origem deslocada de um pixel muda 3,9 bilhões de cor; sem a
  proteção que copia antes de a origem mudar, 5 milhões de pixels de sombra saem errados.
- A checagem reprovou a primeira versão, que devolvia a profundidade da cena depois de o jogo
  já ter desenhado por cima (97% errado). A regra foi refeita (D-031).
- **O que não cobre:** um efeito que leia a profundidade da cena e que não apareça nesses
  trechos (P-007).
- **Lógica:** `tests/cpp/test_resolve_usage.cpp`.

### T-040 Resistência em todas as missões, versão da T-038 (2026-12-23, Release, janela invisível)
- Como a T-037, com outros roteiros: 15 missões e bases, 3 min de jogo em cada, placa
  integrada, 1×. **15 de 15 até o limite de tempo, nenhum crash, nenhum erro novo no log** e
  nenhum aviso de cópia atrasada (P-007).
- 75 capturas revisadas: imagem correta em todas.
- FPS mediano de jogo nas missões que rodaram sozinhas na placa: 84 a 88 nas três de ação, 102
  a 115 nas cinco bases.

### T-041 Menos amostras por pixel na cena (2026-12-23, Release, janela invisível)
- **Ganho** da opção do D-033, placa integrada, janela de 20 a 50 s depois da carga. A selva teve
  2 rodadas intercaladas de cada; as outras, uma só:

  | Trecho | Versão da T-038 | 4 amostras (padrão) | 2 amostras | 1 amostra |
  |---|---|---|---|---|
  | Selva (`level_2`), 2× | 22,9 FPS | 23,2 FPS | 25,5 FPS (**+10%**) | 27,3 FPS (**+17%**) |
  | Floresta (`level_7`), 2× | — | 20,0 FPS | 23,7 FPS (+19%) | 25,8 FPS (+29%) |
  | Base (`hub_1`), 2× | — | 31,6 FPS | 33,7 FPS (+7%) | 36,1 FPS (+14%) |
  | Queda livre (`action_1`), 2× | — | 21,7 FPS | 23,0 FPS (+6%) | 23,2 FPS (+7%) |
  | Selva (`level_2`), 1× | 66,8 FPS | 66,5 FPS | 73,9 FPS (+11%) | 78,8 FPS (+19%) |

- Os ganhos são sobre as 4 amostras da mesma versão. O padrão não ficou mais lento: a diferença
  para a versão anterior (−0,3 e +0,3 FPS) é menor que a variação entre rodadas.
- **Imagem**, em capturas da selva e da base: em 2× as três opções são quase iguais a olho nu.
  Em 1× as bordas ficam serrilhadas e a vegetação ganha um pontilhado. Por isso é opção, e o
  padrão continua 4.
- **Lógica:** a tela de configurações grava, lê e corrige o valor
  (`tests/cpp/test_launcher_config.cpp`); os shaders de cópia de 4 amostras saíram idênticos
  byte a byte aos de antes.

### T-042 Resistência com 1 amostra por pixel (2026-12-23, Release, janela invisível)
- Como a T-040, com outros roteiros e `scene_msaa_samples = 1`, a opção mais diferente do
  padrão: 15 missões e bases, 3 min de jogo em cada, placa integrada, 1×. **15 de 15 até o
  limite de tempo, nenhum crash, nenhum erro novo no log.**
- 75 capturas revisadas: imagem correta em todas, com o pontilhado esperado na vegetação.
- **Consultas de visibilidade:** contariam menos pixels com menos amostras. Contadas em 12
  missões e bases: nenhuma usa. A opção não muda nenhuma conta do jogo.
- **Placa dedicada** (RTX, 2×, sincronia vertical ligada, outro jogo aberto): 60 FPS na selva com 1
  e com 2 amostras, imagem correta nas duas.

### T-043 Contas mais leves nos shaders de pixel (2026-12-23, Release, janela invisível)
- **Ganho** do D-034 contra a versão da T-041, placa integrada, rodadas intercaladas, janela de
  20 a 50 s depois da carga, uma rodada de cada:

  | Trecho | Antes | Depois | Ganho |
  |---|---|---|---|
  | Queda livre (`action_1`), 2× | 22,1 FPS | 26,0 FPS | **+18%** |
  | Hotel (`level_3`), 1× | 106,3 FPS | 118,9 FPS | **+12%** |
  | Selva (`level_2`), 2× | 22,1 FPS | 24,2 FPS | +9% |
  | Base (`hub_1`), 2× | 31,6 FPS | 34,6 FPS | +9% |
  | Floresta (`level_7`), 2× | 20,0 FPS | 21,4 FPS | +7% |
  | Selva (`level_2`), 1× | 65,1 FPS | 68,4 FPS | +5% |

- A selva já tinha sido medida com a versão experimental, em 2 rodadas de cada: +12% em 2× e +6%
  em 1×.

### T-044 Contas mais leves: comparação de imagem (2026-12-23)
- Build que desenha cada quadro duas vezes, com as contas antigas e com as novas, e compara cada
  cópia que o jogo faz da imagem, pixel a pixel.
- **15 missões e bases em 1×**, na primeira faixa da imagem: 31,2 bilhões de pixels de cor, 49 mil
  diferentes: um deles por 9 níveis em 255, os outros por poucos níveis (1 na maioria das
  missões). Profundidade: 9,0 bilhões, **0 diferentes**.
- **3 missões em 2×**, na mesma faixa: 6,0 bilhões de cor, 6 mil diferentes, todos por 1 nível.
  Profundidade: 2,0 bilhões, 0 diferentes.
- Nas outras duas faixas aparecem também as diferenças de arredondamento já conhecidas do D-026.
- **Controles negativos** (selva): errar a raiz em 1% muda 128 milhões de pixels; errar a
  multiplicação em 1% muda 49 milhões.
- **Um falso alarme, explicado:** nas missões 5 e 8 um quadro saía bem diferente, só no instante em
  que a fase começa. Na 8 acontecia também com as mesmas contas dos dois lados: um shader ainda
  compilava em segundo plano e faltava num dos dois desenhos. Repetidas com
  `async_shader_compilation = false`, a diferença some nas duas. Os números acima usam essas
  repetições.

### T-045 Resistência com as contas mais leves (2026-12-23, Release, janela invisível)
- Como a T-042, com outros roteiros: 15 missões e bases, 3 min de jogo em cada, placa integrada,
  1×. 15 de 15 até o limite de tempo, **nenhum crash, nenhum erro novo no log.** Outros testes
  rodavam na mesma placa, então os FPS desta rodada não valem como medida.
- 75 capturas revisadas. 72 corretas; nas 3 últimas da queda livre (`action_1`) o jogo estava
  **parado**: cena escura e imóvel, sem menu. Virou o P-009, que a T-048 identificou como a pausa. A mudança só
  mexe em contas dentro dos shaders, cujo resultado o jogo não lê de volta, e por isso não deve ser a
  causa; isso é dedução, porque o travamento ainda não foi reproduzido nem na versão anterior.
- **Pontos do meio das missões,** 90 s em cada, sem crash e com imagem correta: `level_3` nos
  checkpoints 5, 6, 7 e 9, `level_4` nos 1 a 7, `level_5` nos 1 a 8 e `level_7` nos 1 a 7,
  incluindo três lutas de chefe. O 8 de `level_4` e o de `level_7` fecham o jogo na carga:
  passam do último ponto da missão (ver `REVERSE_ENGINEERING.md`).

### T-046 Resolução interna 1,5× (2026-12-23, Release, janela invisível)
- **FPS** na placa integrada, sem sincronia vertical, janela de 20 a 50 s depois da carga, uma
  rodada de cada:

  | Trecho | 1× (720p) | 1,5× (1080p) | 2× (1440p) | 1,5× contra 2× |
  |---|---|---|---|---|
  | Queda livre (`action_1`) | 103,3 | 41,9 | 26,1 | **+61%** |
  | Hotel (`level_3`) | 120,9 | 51,7 | 33,7 | **+53%** |
  | Base (`hub_1`) | 117,6 | 50,4 | 33,9 | **+49%** |
  | Selva (`level_2`) | 68,4 | 34,3 | 23,5 | **+46%** |

- Quem usa 1× ou 2× não perde nada: os FPS são os da T-043, com até 3% de variação, e os shaders
  desses modos são os mesmos byte a byte.
- **Imagem:** a mesma cena parada em 1×, 1,5× e 2×, em janela de 1920×1080 (`hub_1` e `level_3`):
  mesma composição, luz e sombras. Nessa janela o 1,5× fica mais nítido que o 2×, que é reduzido
  para caber: cada pixel desenhado cai em um pixel da tela.
- **Resistência:** como a T-045, em 1,5× e com outros roteiros: 15 missões e bases, 3 min em cada.
  **15 de 15 sem crash;** 75 capturas revisadas, todas corretas. O único aviso novo é o do P-008.
- **Placa dedicada** (RTX, sincronia vertical ligada, outro jogo aberto): 60 FPS na selva.
- **Tela de configurações:** mostra "1,5x (1920 x 1080)" e grava as três chaves; ida e volta do
  arquivo cobertas por `tests/cpp/test_launcher_config.cpp`.

### T-047 Ganho total contra o SDK original (2026-12-23, Release, janela invisível)
- O mesmo código do jogo com as DLLs do SDK v0.14.0 sem nenhum patch e com os 13 patches. Placa
  integrada, sem sincronia vertical, janela de 20 a 50 s depois da carga, FPS médio:

  | Trecho | 1× original | 1× agora | Ganho | 2× original | 2× agora | Ganho |
  |---|---|---|---|---|---|---|
  | Queda livre (`action_1`) | 26,2 | 103,3 | **3,9×** | 6,5 | 26,1 | **4,0×** |
  | Hotel (`level_3`) | 28,9 | 120,9 | **4,2×** | 7,7 | 33,7 | **4,4×** |
  | Base (`hub_1`) | 29,9 | 117,6 | **3,9×** | 8,4 | 33,9 | **4,0×** |
  | Selva (`level_2`) | 18,4 | 68,5 | **3,7×** | 6,3 | 23,4 | **3,7×** |
  | Floresta (`level_7`) | 23,1 | 79,2 | **3,4×** | 6,4 | 21,8 | **3,4×** |

- **Entre 3,4 e 4,4 vezes os FPS originais; em média 3,8× em 1× e 3,9× em 2×.** Em 1,5×, que o
  SDK não tinha, são 34 a 52 FPS (T-046).
- Uma rodada de cada caso; a selva foi medida duas vezes com a versão atual e variou menos de 1%.
  Vale para esta placa integrada; numa placa forte, com a sincronia vertical ligada, o limite é
  60 FPS.

### T-048 Mais pontos do meio das missões e a pausa que não abre (2026-12-23, Release, janela invisível)
- **Pontos do meio das missões,** 60 a 90 s em cada, placa integrada, sem crash e com imagem
  correta: `level_1` nos checkpoints 1 a 9, `level_3` no 8, `level_8` nos 1 a 12 (incluindo o
  chefe final), `action_1` no 1 e no 2 e `action_3` nos 1 e 2. `level_1` (menos o 2 e o 6) e o 8 de
  `level_3` rodaram em 1,5×. A exceção é uma pausa presa no 2 de `action_1`, abaixo. `action_2`
  ficou de fora: a cópia do save não tem espaço para o número novo.
- **Cobertura somada** (T-045, esta e as rodadas entre elas, `logs/soak/`): todos os checkpoints de
  `level_1` (1 a 9), `level_2` (1 a 7), `level_3` (1 a 9), `level_4` (1 a 7), `level_5` (1 a 8),
  `level_7` (1 a 7) e `level_8` (1 a 12). O começo de cada missão (0) é o da T-033 em diante. Isso
  prova que cada ponto abre e roda, não que a missão foi terminada.
- **Além do último ponto o jogo fecha,** e não é defeito do port: o 10 de `level_1` cai no mesmo
  endereço (`genrex.exe+0x0327be51`) com o SDK original, sem nenhum patch, e o 11 também. O 3 de
  `action_1` e de `action_3` cai como um número inventado (20) em `level_7`.
- **P-009 identificado como a pausa.** O teste reproduziu o travamento mais duas vezes, com dump. Nos
  dois dumps os relógios da cena pararam no START e o da interface seguiu; o menu recebe as teclas
  e não responde. O primeiro caso (T-045) não tem dump, mas a imagem é a mesma. Nos três o A veio
  1,3 s depois do START. **Correção (T-049): isso não é pista,** porque o roteiro de teste aperta o A
  sempre nesse instante. A causa está na D-036.
- **Tentativas de reproduzir de propósito:** 80 pausas com o A em momentos variados, 275 com o A de
  1,28 a 1,40 s e 344 no meio de luta. **699 pausas, nenhuma presa.** A condição estava nos
  três casos vistos, mas sozinha não basta.
- **Hipóteses testadas e descartadas:** o argumento de `setSelection` (as pausas boas mandam o mesmo)
  e um campo não inicializado do filme em Flash (com lixo forçado, 43 de 43 pausas normais). Nada foi
  "corrigido" no escuro: sem causa provada, o código não mudou.

### T-049 A pausa e o menu que travavam: causa provada e corrigida (2026-12-23, Release, janela invisível)
- **Método:** um executável de teste alarga de propósito o intervalo suspeito (de microssegundos para
  3 a 8 ms) e liga ou desliga a correção (D-036) por uma variável. Mesmo programa, mesmos comandos,
  queda livre na placa integrada:

  | Situação | Sem a correção | Com a correção |
  |---|---|---|
  | Pausa, 3 ms entre ler e retirar | **presa na 1ª pausa**, 8 respostas perdidas | 24 de 24 pausas saem, 0 perdidas |
  | "Press START", 8 ms entre ler e retirar | 1 de 2 aberturas sem menu, 1 resposta perdida | 2 de 2 aberturas normais, 0 perdidas |
  | Menu principal, 8 ms entre nome e argumento | 2 de 2 normais | 2 de 2 normais |

- **É o mesmo defeito visto antes:** a pausa presa mostra a cena escura sem painel, como no P-009, e o
  título fica sem opções, com imagem igual à do P-006. No log, a resposta some no instante da limpeza.
- **Versão final, sem intervalo alargado:** 93 pausas em luta sem nenhuma presa; 15 missões e bases, 2
  min em cada, **15 de 15 sem crash**, 30 capturas revisadas, nenhum aviso novo.
- **Menus conferidos por imagem:** pausa com as 4 opções, reiniciar, sair para o título e entrar de
  novo, opções (jogo, som, esquema de controles), evolução, avisos de confirmação e troca de poder.
  Sem teste: a página de resultado e os desafios, que usam o mesmo caminho da pausa.
- **FPS iguais:** 104,7 antes e 104,5 depois (queda livre, 1×, duas rodadas de cada).
- **Testes automáticos:** `tests/cpp/test_menu_replies.cpp`, com 200 mil respostas entre duas threads
  sem perder nenhuma. Os outros testes C++ e os 32 em Python passam.
- **O que isto não prova:** o defeito era raro (3 em mais de mil pausas, 2 em 569 aberturas), então 93
  pausas sem falha, sozinhas, não bastariam. A prova é a comparação da tabela.
- **Achado no caminho (P-010):** ao voltar de uma missão para o título, o vídeo de fundo pisca em rosa e
  verde. Medido pela parte da tela em magenta: 0,3 ou menos (por 10 mil pixels) com o SDK original na
  placa integrada, 72 com ele na RTX a 60 FPS, 70 a 81 com as versões otimizadas na integrada.
  Desligar o resolve direto ou o pulo de cópias não muda nada. Alcance: 0 em 80 s de título na primeira
  abertura, e a cena em vídeo do começo de `level_4` com as cores certas na RTX a 60 FPS.

### T-050 Cores do vídeo do título: causa provada e corrigida (2026-12-23, Release, janela invisível)
- **Onde a cor se perde:** o vídeo tem três planos (brilho, azul, vermelho) e dois quadros que se
  alternam. Comparando cada captura com o vídeo decodificado à parte, brilho e azul estão sempre no
  quadro certo. O vermelho, em parte das capturas, está parado sempre na mesma imagem.
- **Causa:** o jogo troca de vídeo liberando e pedindo de novo a mesma memória. Em 5.572 alocações,
  só 9 vieram com páginas que a placa ainda dava como válidas: os três planos de um quadro, em três
  aberturas de vídeo. Depois da troca, o plano vermelho não recebeu **nenhum** aviso de
  escrita, contra 76 e 18 nos outros dois. Esses se salvam por serem vizinhos de memória vigiada; o
  vermelho fica isolado.
- **Mesmo programa, correção desligada e ligada** (saída de `level_4` para o título, 21 capturas):

  | Execução | Capturas com o vermelho fora do quadro |
  |---|---|
  | Desligada, RTX, três rodadas | 11, 8 e 9 de 21 |
  | Ligada (primeira versão dela), RTX | 0 de 21 |
  | Ligada (primeira versão dela), placa integrada | 0 de 21 |
  | Versão final, RTX | 0 de 21 |
  | Versão final, placa integrada | 0 de 21 |

- **Teste automático no SDK** (`heap_allocation_test.cpp`): falha sem a correção, passa com ela. Os
  outros testes de kernel do SDK passam (952), assim como os testes C++, os de patches e os 32 em Python.
- **Regressão:** 15 missões e bases, 1 min em cada, metade em cada placa: **15 de 15 sem crash**,
  75 capturas revisadas.
- **Um caso à parte (P-011):** numa das execuções, em `hub_5`, as salas sumiram e só portas e
  personagens apareciam. O mesmo roteiro, com pequenos atrasos, não repetiu isso em 16 tentativas com
  a correção nem em 16 sem ela; 12 min de partidas aleatórias em cada uma
  também não. A correção não explica o caso: ela só provoca uma releitura, e o SDK já relê toda a
  geometria a cada quadro (medido: ~700 páginas por quadro). As salas ficaram fora por milhares de
  quadros, então o jogo não as mandou desenhar. Causa em aberto.
- **FPS iguais:** 104,6 antes e 105,2 depois (queda livre, 1×, placa integrada, duas rodadas de cada).
