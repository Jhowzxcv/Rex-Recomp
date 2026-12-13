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
