# Progresso

## Estado atual (topo sempre atualizado)

- **Fase:** 0 — Preflight, quase concluída.
- **Bloqueios:** B-001 (arquivos do jogo) e B-002 (VS 2026 Build Tools),
  ambos dependem do proprietário — ver `docs/BLOCKERS.md`.
- **Próximo passo assim que B-002 sair:** compilar e instalar o SDK
  (`cmake --preset win-amd64` + `--target install` no submódulo, dentro do
  Developer PowerShell), conferir `rexglue --version`, rodar os testes do SDK.
- **Próximo passo assim que B-001 sair:** `inspect_game.py` nos arquivos,
  registrar Title/Media ID e hashes, baseline no Xenia (Fase 1), análise
  binária (Fase 2), `rexglue init` (Fase 3).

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
