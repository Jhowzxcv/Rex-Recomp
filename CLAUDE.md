# CLAUDE.md — Rex-Recomp

Instruções permanentes do projeto. Valem para o Claude Code (orquestrador) e,
via AGENTS.md, para os agentes colaboradores. Leia este arquivo e
`docs/PROGRESS.md` ao retomar o trabalho depois de compactação ou reinício.

## Missão

Port nativo Windows x86-64 de **Generator Rex: Agent of Providence** (Xbox 360,
2011, Virtuos/Activision, Title ID `415608AD`) por **recompilação estática** do
`default.xex` original (PowerPC → C++ → x86-64) sobre o **ReXGlue SDK**, usando
os assets originais e o runtime do SDK. Não é emulador, launcher do Xenia,
streaming, remake nem demo. Concluído só quando os critérios de
`docs/ROADMAP.md` § "Critérios de conclusão" forem cumpridos com evidência.

## Regras inegociáveis

1. **Material proprietário nunca sai desta máquina.** XEX, imagem de disco,
   assets, código em `generated/` e dumps não vão para Git remoto, artefatos,
   issues, nem para o Codex/Antigravity. Aos agentes só vão: código próprio,
   logs sanitizados, endereços/assinaturas pontuais necessários ao diagnóstico.
2. **Sem pirataria.** Os arquivos do jogo vêm do proprietário (cópia dele). Não
   baixar o jogo de sites de ROM/ISO.
3. **Nada de push** nem repositório remoto sem autorização explícita.
4. **Sem resultados inventados.** Não simular arquivos, testes ou análises.
   Sucesso de agente só vale depois de revisado e testado aqui.
5. **Stubs são dívida registrada.** Stub temporário que devolve sucesso entra em
   `docs/KNOWN_ISSUES.md` (seção Stubs) e é removido antes de declarar o
   subsistema funcional.
6. **Não mudar os critérios de conclusão** para facilitar.
7. Segurança da máquina: não desativar Defender/UAC, não rodar scripts remotos
   sem ler, instaladores só de fonte oficial com hash ou assinatura conferida.

## Layout

```
third_party/rexglue-sdk/  submódulo, ReXGlue SDK fixado em v0.14.0 (54dc932a01)
tools/                    ferramentas portáteis (CMake, Ninja, Ghidra) — gitignored
assets/                   arquivos do jogo (default.xex + dados) — gitignored
generated/                saída do `rexglue codegen` — gitignored
src/                      código próprio (main.cpp, hooks, correções)
config/                   configurações do port (cvars, perfis)
scripts/                  setup, checagem, inspeção, build, run
tests/                    testes próprios (unitários, replay de input)
references/               clones de projetos de referência — gitignored
docs/                     acompanhamento (ver abaixo)
logs/                     logs brutos e saídas de agentes — gitignored
build/ out/ dist/         saídas de build — gitignored
```

O `CMakeLists.txt`, o `CMakePresets.json`, o `genrex_manifest.toml` e
`src/main.cpp` / `src/genrex_hooks.cpp` são gerados por `rexglue init`
(nome do projeto: `genrex`) quando o `default.xex` estiver em `assets/`.

## Ferramentas e comandos

- Python: `py -3.13` (o `python` desta máquina é o stub da MS Store).
  Scripts que leem arquivos do jogo rodam com `-I`.
- Ambiente: `pwsh scripts/check-env.ps1` (código 0 = pronto).
- Ferramentas portáteis: `pwsh scripts/setup-toolchain.ps1` (hash fixado).
- VS 2026 Build Tools: `scripts/install-vs-buildtools.ps1` — roda o
  proprietário (licença + UAC).
- Identificar arquivos do jogo: `py -3.13 -I scripts/inspect_game.py <xex|pasta|iso>`.
- Pipeline do jogo (todos com log em `logs/<área>/`; funções comuns em
  `scripts/lib/common.ps1`):
  1. `scripts/scan-game-archive.ps1 -Archive <pacote> [-Password ...]` — Defender + estrutura;
  2. `scripts/prepare-assets.ps1 -Source <iso|pasta>` — `rexglue vfs dump` → `assets/`;
  3. `scripts/run-xenia-baseline.ps1 [-Seconds N]` — referência no Xenia;
  4. `scripts/init-project.ps1` — `rexglue init` (uma vez);
  5. `scripts/codegen.ps1 [-Apply]` — codegen isolado; `-Apply` declara alvos de
     `bl` em `config/functions.toml` (D-012);
  6. `scripts/build-game.ps1 [-Config Debug]` → `scripts/run-game.ps1 [-Seconds N]`.
- Fase 2: `scripts/ghidra-analyze.ps1` (Ghidra 12.2 + XEXLoaderWV + JDK 25 de
  `tools/jdk`) → `logs/ghidra/<data>/functions.csv|blocks.csv|strings.tsv`;
  `codegen.ps1` usa o `functions.csv` mais recente para localizar alvos de `b`.
- SDK: `scripts/build-sdk.ps1` (instala em `third_party/rexglue-sdk/out/install`).
- Testes próprios: `py -3.13 -I -m unittest discover -s tests -v` e
  `pwsh -NoProfile -File tests/test_prepare_assets.ps1`.
- Xenia Canary (só referência): variável `GENREX_XENIA` ou `-Xenia` (nesta máquina, `C:\Emuladores\Xenia\xenia_canary.exe`).

## Ciclo de trabalho

Tarefa de maior prioridade → evidência → hipótese → (Codex/Antigravity se
útil) → mudança pequena → compilar → executar → logs → testar → comparar com o
Xenia → revisar → registrar em `docs/` → commit coerente → próxima.
Abordagem que falhou duas vezes vai para análise independente de outro agente.

## Documentos de acompanhamento (manter sempre atualizados)

| Arquivo | Conteúdo |
|---|---|
| `docs/ROADMAP.md` | fases, critérios de saída, critérios de conclusão |
| `docs/PROGRESS.md` | diário datado; estado atual e próximo passo no topo |
| `docs/TECHNICAL_DECISIONS.md` | decisões numeradas (D-xxx) com motivo |
| `docs/KNOWN_ISSUES.md` | defeitos abertos e stubs temporários |
| `docs/REVERSE_ENGINEERING.md` | fatos do binário e procedimentos |
| `docs/AGENT_REPORTS.md` | resumo revisado de cada tarefa delegada |
| `docs/TEST_REPORT.md` | testes executados, com evidência |
| `docs/GAME_COMPATIBILITY.md` | matriz por missão |
| `docs/BLOCKERS.md` | bloqueios externos e a ação exata do proprietário |

## Commits

Mensagens em português, uma mudança coerente por commit, terminando com:
`Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
Nunca `git add` de `assets/`, `generated/`, `logs/`, `tools/`, `references/`.
