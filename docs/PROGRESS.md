# Progresso

## Estado atual (topo sempre atualizado)

- **O port roda nativamente** em Debug, RelWithDebInfo e Release: boot, logos e
  cutscenes em Bink, menu (New Game, Continue, Options com Game/Sound/Controls
  Layout, Credits), gameplay da 1ª fase (queda livre e Boogie Pack), dano,
  morte e checkpoint, saves entre sessões, conquistas, áudio medido, 60
  leituras de controle/s. 27 execuções sem crash do jogo e sem nenhuma chamada
  não implementada do SDK (T-017 a T-021).
- **Para jogar:** `jogar.bat` (ou `dist/genrex/jogar.bat`), guia em
  `docs/INSTALL.md`, roteiro de campanha em `docs/PLAYTEST.md`.
- **Revisão independente** do Codex feita e corrigida (AR-003).
- **Crash do playtest corrigido na causa** (D-016, T-023): as conquistas
  enfileiravam um APC falso que desincronizava a thread principal e a de
  render; depois de lutas o render lia modelos destruídos. Crash reports agora
  são simbolizados com `scripts/symbolize_crash.py`.
- **Dump automático no crash** (D-017, T-024): cada crash grava um dump de
  ~0,75 GB com a memória do guest e as pilhas de todas as threads, lido por
  `scripts/read_crash_dump.py` — um crash basta para o diagnóstico.
- **Tela de configurações** `Rex-Recomp.exe` (D-018, T-025): vídeo (modo,
  janela, resolução interna 1×, 1,5×, 2× ou 3×, suavização da cena, FXAA, filtro, taxa de quadros
  30/60/monitor/sem limite, FPS na tela), áudio, controles e idioma; grava o `genrex.toml` e
  inicia o jogo. FPS no jogo com F5.
- **Instalação automática** (D-019, T-026): clonar, jogo em `game/` e dois
  cliques em `setup/setup.bat` — atalho na área de trabalho em ~9 min (do zero,
  com o Visual Studio já instalado), com barra de progresso.
- **Desempenho em placas fracas** (D-021, D-022, T-028): o gargalo é a GPU. As
  correções do SDK ficam em `patches/rexglue-sdk/` e entram sozinhas no build.
  Primeiro ganho: shaders de pixel mais leves, +41% de FPS na placa integrada
  (26 → 37 FPS). Segundo: limpezas sem cópia prévia (D-023, T-029), +18%
  (37 → 44 FPS). Terceiro: resolve direto para a memória (D-024, T-030), +42%
  (44 → 62 FPS). Medidos na queda livre. Quarto: o resolve direto também em resolução
  interna maior (T-031), +36% em 2×. Quinto: cada objeto desenhado uma vez, em vez de uma
  por faixa da imagem (D-026, T-032): selva 28,6 → 46,4 FPS (+62%), queda livre +8%, as
  outras missões medidas +20 a +28%. Sexto ao nono: limpezas sem cópia, texturas carregadas
  direto, shaders de vértice mais leves e tamanho de textura pronto (D-027 a D-030, T-034):
  selva 46,4 → 61,9 FPS (+33%), o mesmo ganho em 2×, e +23 a +37% nas outras missões
  medidas. Décimo: cópias que nada lê deixam de ser feitas (D-031, T-038): +5 a +9% em 1×,
  +12% em 2×. Décimo primeiro: contas mais leves nos shaders de pixel (D-034, T-043): +5 a +12%
  em 1×, +7 a +18% em 2×. Medição e testes de fundo: `docs/TESTING.md`.
- **Suavização da cena como opção** (D-033, T-041): 2 ou 1 amostras por pixel em vez de 4, na
  tela de configurações. Em 2× rende de +6 a +29% com imagem quase igual; o padrão não muda.
- **Ganho total na placa integrada** (T-047): de 3,4 a 4,4 vezes os FPS do SDK original nos cinco
  trechos medidos. Selva 18 → 68 FPS em 1× e 6 → 23 FPS em 2×.
- **Resolução interna 1,5× (Full HD)** (D-035, T-046): entre 1× e 2×, que o SDK não tinha. Na
  placa integrada rende de +46 a +61% de FPS contra 2×; 15 missões e bases sem crash.
- **O que resta de desempenho:** a selva (`level_2`) é a cena mais pesada medida: ~15 ms por
  quadro em 1× e ~43 ms em 2× na placa integrada. O grosso agora é desenhar a cena em si;
  sobram as cópias de 4x para 1x antes dos efeitos de tela (~0,9 ms em 1×).
- **Qualquer missão abre direto em teste** (D-025): resistência, medição e comparação de
  imagem cobrem as 15 missões e bases, não só a queda livre. As 15 rodaram 3 min cada sem
  crash, em cinco versões (T-033, T-037, T-040, T-042, T-045); terminá-las ainda depende de alguém
  jogar.
- **O meio das missões também abre em teste:** o save guarda o número do checkpoint, e uma
  cópia dele pode apontar para outro (`scripts/save_checkpoint.py`). Todos os de `level_1` a
  `level_8` já rodaram sem crash, chefes incluídos (T-045, T-048). Falta `action_2`.
- **Pausa que travava e menu do título que não aparecia: corrigidos** (D-036, T-049). Era uma falha do
  próprio jogo: a resposta do menu se perdia entre duas threads.
- **Cores do vídeo do título corrigidas** (D-037, T-050): ao voltar de uma missão, o fundo piscava em
  rosa e verde. Era um defeito do SDK, que não via a memória do vídeo ser trocada.
- **Falta:** a campanha inteira (7 missões + hubs) — jogar com controle é o
  caminho.

## Diário

### 2026-12-13 — Fase 0
- CLIs: `codex` 0.173.0 e `agy` 1.5.22 presentes e autenticados.
- Ambiente: Git 2.47.1 (+LFS 3.6.0), Python 3.13.3 (`py -3.13`), Java 23,
  Node 24, gh 2.95. **Faltam** VS/MSVC, Windows SDK, Clang, CMake, Ninja.
  Disco: 64 GB livres em `C:` (único volume).
- Jogo: busca completa em `C:` — nenhum `.xex`, ISO de Xbox 360 ou contêiner
  GOD/STFS. Xenia Canary em `C:\Emuladores\Xenia` sem conteúdo instalado.
- Repositório `Rex-Recomp` criado (`main`).
- ReXGlue SDK `v0.14.0` adicionado como submódulo recursivo.
- Toolchain portátil instalada com hash conferido: CMake 4.5.1, Ninja 1.13.2,
  Ghidra 12.2, XEXLoaderWV 12.2.
- Scripts: `setup-toolchain.ps1`, `install-vs-buildtools.ps1`,
  `check-env.ps1`, `inspect_game.py` (+ 3 testes ok).
- Agentes: AR-001 (Antigravity, pesquisa) e AR-002 (Codex, auditoria do SDK)
  concluídos, revisados e incorporados (`docs/AGENT_REPORTS.md`).
- Documentos de acompanhamento, `CLAUDE.md` e `AGENTS.md` criados.
- VS Build Tools: 1ª tentativa saiu com 87 (`--norestart` sem `--quiet`);
  corrigido, reinstalado com sucesso — 18.13, Clang 22.1.3. `check-env`
  só reprova `assets/default.xex` (esperado).
- Ferramentas de verificação do jogo: 7-Zip 26.06 portátil,
  `scan-game-archive.ps1` (autoteste com 4 pacotes sintéticos: 1 aprovado,
  3 reprovados como esperado), `inspect_game.py` com SHA-1/CRC32 e
  comparação com o Redump (5/5 testes). Redump confirmou serial AV-2221 e
  XGD2. Commit `5816a6b`.
- SDK: `scripts/build-sdk.ps1` (Developer Shell x64 + CMake/Ninja fixados +
  Clang do VS). Três configurações instaladas, `rexglue --version` = 0.14.0.
  Testes do SDK: 2738/2740 (T-008).
- Preparação sem o jogo (pedido do proprietário: "deixa pronto o que puder"):
  `scripts/lib/common.ps1` (Developer Shell, rexglue, logs), 
  `prepare-assets.ps1`, `init-project.ps1`, `codegen.ps1` +
  `codegen_errors.py`, `build-game.ps1`, `run-game.ps1`,
  `run-xenia-baseline.ps1`; `config/functions.toml` (include do manifesto);
  `tests/synthetic.py` (XEX2 e ISO GDFX sintéticos). Decisões D-011 a D-013,
  testes T-009 a T-012.
- Ghidra: o 12.2 exige Java 25 (a máquina tem 23) — D-003 corrigido, Temurin
  25 portátil em `tools/jdk` com hash conferido. `ghidra-analyze.ps1` +
  `scripts/ghidra/ExportProgramInfo.java` testados (T-013); o `functions.csv`
  alimenta o `codegen_errors.py` para alvos de `b`.
- Arquivos do jogo recebidos às 13:39. Definições do
  Defender atualizadas (1.465.80.0) antes da varredura.
- `scan-game-archive.ps1`: **APROVADO** — Defender sem ameaças no RAR e na
  pasta extraída, CRC ok, 181 arquivos, nenhum executável Windows; só 3
  atalhos `.url` do pacote (ignorados). Relatório `logs/scan/scan-20261213-134014.md`.
- O pacote é a pasta do disco já extraída (não ISO). `prepare-assets.ps1`
  copiou 178 arquivos para `assets/`; XEX de varejo íntegro, Title ID
  `415608AD`, Media ID `5C2E8DF3`, v0.0.0.2. B-001 fechado. Fatos do XEX em `docs/REVERSE_ENGINEERING.md`.
- A pedido do proprietário, fechados apps que ocupavam RAM (disponível 5,6 → 18,1 GB).
- 1º build Debug: tabela de salto com entrada falsa (D-014) → corrigida;
  `check_generated.py`. Build ok (T-016).
- Driver de entrada "script" (D-015). Execução nativa até a 1ª fase (T-017).
- Ghidra estourou o heap padrão (2 GB) na análise; `-MaxMem 8G` e nova rodada.
- Alias do GitHub `Jhowzxcv` como autor no README e nos fontes próprios.
- 16:16 o PC desligou: repositório íntegro (`git fsck`), 12 `.obj` do
  RelWithDebInfo e o `.prp` do Ghidra zerados — refeitos (T-019).
- Ferramentas: modo ao vivo do controle, `speed`/`set`/`mem`, `audio_peak`,
  `ghidra-decompile.ps1` (+ `codegen_bounds.py`), lançador `jogar.bat`.
- Motor da Virtuos ("Moteur", `EngineNative.exe`): comandos de desenvolvedor
  via `autoexec_commands.txt` (só profiling/memória; sem pular fase), menu de
  debug nos dados (`debugmenufinal`) sem acesso achado no varejo.
- Testes em janela 1280x720 por padrão (o SDK abre em tela cheia).

### 2026-12-23 — Desempenho em placas fracas
- Pedido do proprietário (um amigo joga a ~30 FPS numa placa integrada): otimizar,
  testar crashes e publicar cada ganho, sem atrapalhar o uso do PC.
- `run-game.ps1 -Hidden` (área de trabalho separada, sem som nem foco),
  `bench.ps1` (comparação intercalada), `genrex.log_fps` e medidor de tempo de GPU
  (`patches/dev/`). Na placa integrada: CPU abaixo de 2,5 ms por quadro, GPU 38 ms.
- Trocar opções do SDK não rendeu nada mensurável; o custo estava nos shaders de
  pixel traduzidos (D-022). Resultado em T-028.
- Linha do tempo de um quadro (25 ms depois do ganho): ~4,5 ms em cópias entre
  alvos logo antes de limpezas que apagam o que foi copiado, ~5 ms em resolves de
  profundidade, ~3 ms em resolves de cor.
- Missões abertas direto pelo evento que o roteiro do jogo usa (D-025). A selva mostrou o
  gargalo que a queda livre escondia: 6332 desenhos por quadro, cada objeto três vezes.
- Resolve direto em 2× (T-031) e faixas desenhadas de uma vez (D-026, T-032).
- Achado no caminho: o desfazer dos patches do SDK deixava um arquivo para trás quando um
  patch cria e outro muda o mesmo arquivo; corrigido em `sdk-patches.ps1` com teste.
- Resistência nas 15 missões e bases, sem crash (T-033).
- Visto uma vez: "Continue" sem resposta no menu (P-006), ainda sem causa.
- Mais quatro patches (D-027 a D-030), medidos um a um (T-034) e comparados com o caminho
  antigo no mesmo quadro (T-035, T-036). O maior ganho veio dos shaders de vértice.
- A checagem de imagem era cega em 2× e um controle negativo não acusava nada; achado por
  desconfiar de um "zero diferenças" bom demais, e refeito antes de publicar (T-036).
- Décimo patch (D-031): um registro de quem lê a memória mostrou que quatro cópias por quadro
  nunca eram lidas. A primeira versão devolvia a profundidade errada se alguém a lesse; a
  comparação de imagem acusou e a regra mudou antes de publicar (T-038 a T-040).
- Três tentativas sem ganho mensurável registradas para não serem refeitas (D-032).
- Suavização da cena como opção (D-033), testada nas 15 missões com 1 amostra (T-041, T-042).
- O save é um XML simples e guarda o checkpoint da missão: a resistência passou a cobrir o
  meio das missões, não só o começo (`docs/REVERSE_ENGINEERING.md` § Save).
- Contas mais leves nos shaders de pixel (D-034). A comparação de imagem acusou um quadro
  diferente em duas missões; a causa era do teste (um shader ainda compilando), provada com um
  controle de contas iguais e com a compilação na hora (T-044).
- Resolução interna 1,5× (D-035), a pedido do proprietário. A primeira versão falhava em
  `level_4` e `hub_3`, que copiam um alvo com outro formato logo na carga; a terceira pula essa
  cópia com um aviso (P-008). Medida e testada nas 15 missões (T-046).
- Uma execução da queda livre ficou parada, sem menu (P-009). Parecia a cena da morte; era a
  pausa, como a T-048 mostrou depois. Não voltou em 364 pausas nem em 46 mortes provocadas. Dois alarmes do próprio teste pareciam o defeito e não eram:
  num, o detector esperava o comando errado; no outro, era a tela "Controls Layout", que só sai
  com B. As capturas desfizeram os dois.
- Ganho total medido contra o SDK original: de 3,4 a 4,4 vezes (T-047).
- Os checkpoints que faltavam em `level_1`, `level_3` e `level_8` passaram, e o P-009 foi
  reproduzido com dump: é a pausa que não abre, não a tela de morte. 699 pausas automáticas depois
  não o repetiram, então segue em aberto, sem correção no escuro (T-048).
- Causa do P-009 e do P-006 encontrada e corrigida (D-036, T-049): a resposta do menu em Flash chegava
  por uma thread e era apagada por outra antes de ser lida. Alargar esse intervalo de propósito trava
  o jogo na primeira pausa; com a correção, 24 de 24 saem. A "pista" do A a 1,3 s era do roteiro de
  teste, não do defeito.
- Ao conferir os menus apareceu o P-010 (cores do vídeo do título), que o SDK original também tem.
- Causa do P-010 encontrada e corrigida no SDK (D-037, T-050): a placa lia a memória do vídeo anterior
  depois de liberada, e o vídeo novo no mesmo endereço era escrito sem aviso.
