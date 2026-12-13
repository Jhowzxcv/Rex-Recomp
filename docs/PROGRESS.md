# Progresso

## Estado atual (topo sempre atualizado)

- **Fase:** 0 concluída; início das Fases 1 (Xenia), 2 (Ghidra) e 3 (recompilação).
- **B-001 e B-002 fechados.** Jogo em `assets/` (178 arquivos, 3,65 GiB):
  cópia de varejo verificado (T-014) — ressalva em B-001.
  XEX: Title ID `415608AD`, Media ID `5C2E8DF3`, v0.0.0.2, XDK 20764,
  `EngineNative.exe`; Bink + FMOD Ex (FSB4).
- **ReXGlue SDK 0.14.0 compilado e instalado**; testes do SDK 2738/2740 (T-008).
- **Pipeline** (T-009 a T-013), na ordem de uso:
  1. `scripts/scan-game-archive.ps1` ✔  2. `scripts/prepare-assets.ps1` ✔
  3. `scripts/run-xenia-baseline.ps1` (Fase 1)
  4. `scripts/init-project.ps1` → `scripts/codegen.ps1 -Apply` (Fase 3)
  5. `scripts/build-game.ps1` → `scripts/run-game.ps1 -Seconds 60`
  - Fase 2: `scripts/ghidra-analyze.ps1` (funções/strings/seções)
- **Próximo:** referência no Xenia, Ghidra, `init` + codegen + build.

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
