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
