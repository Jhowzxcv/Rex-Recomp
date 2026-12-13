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
