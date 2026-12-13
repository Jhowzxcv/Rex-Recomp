# Relatórios dos agentes

Resumo revisado de cada tarefa delegada. A saída bruta fica em `logs/agents/`
(fora do Git). "Conferido" = verifiquei na fonte; "corrigido" = o agente errou.

## AR-001 — Antigravity: pesquisa da Fase 0 (2026-12-13)

- **Agente/modelo:** `agy` 1.5.22, `gemini-4-neon-high`, headless, só web.
- **Saída bruta:** `logs/agents/agy-phase0-research.md` (17,7 kB).
- **Tarefa:** identificar o título, engine/middleware, avaliar projetos de
  recomp, issues do ReXGlue relevantes e ferramentas.
- **Conferido:**
  - Title ID `415608AD`, rótulos `state-gameplay` + `tech-physics-physx`,
    crash do Xenia após o Slam Cannon — `gh issue view 1911 -R xenia-project/game-compatibility`.
  - Issues do SDK #740 (jump tables cortadas, aberta), #316, #447, #655, #187
    existem e têm o assunto descrito.
  - Licenças e último push de 8 repositórios de referência (`gh repo view`).
- **Corrigido:**
  - "gb92/ProjectRecomp não existe" → **errado**: existe, é o port de
    Tony Hawk's Project 8, BSD-3-Clause, push em 2026-09-04.
  - Licença do ReXGlue: o GitHub mostra "Other"; o texto do `LICENSE` é
    BSD-3-Clause com atribuição ao Xenia (conferido).
- **Não verificado (fica como hipótese):** Games on Demand de 2012 retirado;
  serial AV-2221 região livre; XGD2; ausência de DLC; engine própria da
  Virtuos (não UE3).
- **Útil:** extratores de ISO sugeridos (x360-rs, XboxImageExtractor,
  extract-xiso) — desnecessários porque o próprio SDK tem `rexglue vfs dump`.

## AR-002 — Codex: auditoria do ReXGlue v0.14.0 (2026-12-13)

- **Agente/modelo:** `codex exec` 0.173.0, modelo padrão (gpt-6.2-sol),
  esforço high, `-s read-only`, `--ephemeral`, cwd = submódulo do SDK.
- **Saída bruta:** `logs/agents/codex-phase0-sdk-audit.md` (15,5 kB).
- **Tarefa:** pipeline de codegen, manifest, lacunas de instruções, modelo de
  memória/threads, tabela de exports parciais/stub, backends, toolchain,
  riscos e primeiros passos.
- **Conferido por amostragem (4/4):** `[vector_math]` padrão `fast`
  (`manifest.md:204`); `XamContentOpenFile` devolve `X_ERROR_FILE_NOT_FOUND`;
  o stub loga e não mexe em `r3`; `gpu.driver=any` → D3D12 no Windows.
- **Corrigido:** o nome da macro é `REX_STUB` (o relatório disse
  `REX_EXPORT_STUB`).
- **Resultado incorporado:** `docs/KNOWN_ISSUES.md` (tabela de stubs),
  `docs/REVERSE_ENGINEERING.md` (pontos de atenção), D-002/D-004/D-006.

## AR-003 — Codex: revisão independente do código próprio (2026-12-13)

- **Agente/modelo:** `codex exec` 0.173.0, `gpt-6.1-sol`, `-s read-only`, numa
  cópia feita com `git archive HEAD` (só o que está no Git: código e docs
  próprios; nada do jogo, nada de `generated/`). O ambiente do Codex bloqueou a
  criação de processos — a revisão foi estática.
- **Saída bruta:** `logs/agents/codex-review-20261213.md`.
- **13 achados, todos conferidos no código e corrigidos (commit desta data):**

| # | Onde | Gravidade | Correção |
|---|---|---|---|
| 1 | `package-dist.ps1` apagava `dist/genrex` inteiro (saves em `user/`) | alta | atualiza só `.exe`/`.dll`; `user/ cache/ logs/` e `genrex.toml` editado preservados |
| 2 | `memtool`: `std::stod` e `args.substr(5)` lançavam exceção dentro de `GetDeviceState` | alta | conversões sem exceção, mensagens de uso; teste de fumaça com 7 comandos malformados: sem crash |
| 3 | `memtool`: endereço/valor truncados (`0x143F24C78`, `256` como `u8`) | alta | consumo total, endereço ≤ 32 bits, valor dentro da largura do tipo |
| 4 | `memtool`: corrida entre `VirtualQuery` e o acesso | alta | **aceito e documentado**: ferramenta só de teste; janela curta, não zero (comentário no código e `docs/TESTING.md`) |
| 5 | busca descartava bloco de 64 KiB parcialmente protegido | média | `scan` e `next` por página de 4 KiB |
| 6 | roteiro aceitava `nan`/`inf` e soma que estoura | média | `isfinite` no tempo e em início+duração; 3 casos novos no teste C++ |
| 7 | `inspect_game.py`: `strtab_size` sem limite | média | limitada ao cabeçalho; teste com `0xFFFFFFFF` |
| 8 | `run-game`/`run-xenia-baseline`: aspas sem escape (`C:\Meus saves\`) | média | `ConvertTo-WinArgument`/`Join-WinArguments` (regra do CRT); `tests/test_winargs.ps1` ida e volta, 9 casos |
| 9 | `-Saves` relativo ia para pastas diferentes | média | caminho absoluto antes de criar e passar |
| 10 | `setup-toolchain -Only 7zr,7zip` não casava nada | média | separa por vírgula, recusa nome desconhecido |
| 11 | LLVM portátil aceito no check-env mas não usado no build | média | `Enter-GenRexDevShell` usa `tools/llvm` se o Clang do VS for < 22 |
| 12 | `import_status.py`: `//.*` com `re.S` engolia o corpo | média | comentários de bloco e de linha tratados à parte; teste com comentário antes do stub; totais revalidados (259/41/2, iguais) |
| 13 | `prepare-assets`: destino relativo quebrava o inventário | baixa | destino absoluto + `GetRelativePath` |

- **Testes depois das correções:** Python 19/19, C++ ok, escape de argumentos
  9/9, `test_prepare_assets.ps1` ok, todos os `.ps1` sem erro de sintaxe,
  Release recompilado (0 avisos) e testado.
