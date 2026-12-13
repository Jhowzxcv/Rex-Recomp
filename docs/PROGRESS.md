# Progresso

## Estado atual (topo sempre atualizado)

- **Fases:** 0 e 3 concluídas; 1, 2 e 4 em andamento.
- **O port roda nativamente:** `genrex.exe` (Debug) faz boot, toca os logos em
  Bink, mostra o título e o menu e entra na 1ª fase (queda livre) sem crash
  (T-017). Nenhum stub do SDK foi acionado até ali.
- **Controle virtual por roteiro** (`--hid.drivers=script`, D-015) para testes
  sem teclado: `run-game.ps1 -InputScript tests/input/<roteiro>.txt`.
- Correção de codegen: tabela de salto de `sub_824D6108` (D-014); checagem
  automática do código gerado no `codegen.ps1`.
- Jogo em `assets/` (pacote verificado, ressalva em B-001).
- **Próximo:** jogar a 1ª fase inteira por roteiro e conferir áudio; build
  Release/RelWithDebInfo para desempenho; Ghidra com 8 GB (strings e
  `autoexec_commands.txt` para pular para cada missão); matriz de missões.

## Diário

### 2026-12-13 — Fase 0
- CLIs: `codex` 0.173.0 e `agy` 1.5.22 presentes e autenticados.
- Ambiente: Git 2.47.1 (+LFS 3.6.0), Python 3.13.3 (`py -3.13`), Java 23,
  Node 24, gh 2.95. **Faltam** VS/MSVC, Windows SDK, Clang, CMake, Ninja.
  Disco: 64 GB livres em `C:` (único volume).
- Jogo: busca completa em `C:` — nenhum `.xex`, ISO de Xbox 360 ou contêiner
  GOD/STFS. Xenia Canary em `C:\Emuladores\Xenia` sem conteúdo instalado.
- Repositório criado em `<repositório>` (`main`).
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
- Download do jogo  parado em ~1,1 GB de 3,55 GB por volta das 05:40;
  avisado o proprietário.
- Download retomado devagar (1,8 GB às 07:00, 1,9 GB às 07:20; 0,04–0,24 MB/s).
  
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
- Download às 08:01: 2,24 GB de 3,55 GB (~0,13 MB/s).
- Download concluído às 13:39 (RAR 3.554.914.928 bytes). Definições do
  Defender atualizadas (1.465.80.0) antes da varredura.
- `scan-game-archive.ps1`: **APROVADO** — Defender sem ameaças no RAR e na
  pasta extraída, CRC ok, 181 arquivos, nenhum executável Windows; só 3
  atalhos `.url` do pacote (ignorados). Relatório `logs/scan/scan-20261213-134014.md`.
- O pacote é a pasta do disco já extraída (não ISO). `prepare-assets.ps1`
  copiou 178 arquivos para `assets/`; XEX de varejo íntegro, Title ID
  `415608AD`, Media ID `5C2E8DF3`, v0.0.0.2. B-001 fechado com ressalva
  (cópia de varejo). Fatos do XEX em `docs/REVERSE_ENGINEERING.md`.
- Usuário pediu para fechar apps que consumiam RAM: fechados Opera GX, Chrome,
  apps de terceiros
  (RAM disponível 5,6 → 18,1 GB); Krita não fechou (pede para salvar) e ficou.
- 1º build Debug: tabela de salto com entrada falsa (D-014) → corrigida;
  `check_generated.py`. Build ok (T-016).
- Driver de entrada "script" (D-015). Execução nativa até a 1ª fase (T-017).
- Ghidra estourou o heap padrão (2 GB) na análise; `-MaxMem 8G` e nova rodada.
- Alias do GitHub `Jhowzxcv` como autor no README e nos fontes próprios.
