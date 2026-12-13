# ROADMAP

Fases do projeto, com critério de saída verificável. Uma fase só fecha com a
evidência registrada em `docs/TEST_REPORT.md`.

| Fase | Objetivo | Critério de saída | Estado |
|---|---|---|---|
| 0 Preflight | CLIs, ambiente, arquivos do jogo, pesquisa, estrutura | `scripts/check-env.ps1` = 0; `assets/default.xex` validado (Title ID `415608AD`); documentos criados | **concluída** 13/12 (T-014) |
| 1 Baseline no Xenia | Referência comportamental | Boot, menus, 1ª missão, áudio, saves registrados com logs/capturas em `docs/GAME_COMPATIBILITY.md` | **em andamento**: boot até o título (T-015); falta menu/missão/áudio/saves no Xenia |
| 2 Análise binária | Conhecer o XEX | Cabeçalho, imports, libs estáticas (XDK/PhysX), módulos extras, `.pdata`, jump tables, engine identificada com evidência em `docs/REVERSE_ENGINEERING.md` | pendente |
| 3 Recompilação inicial | Primeira build x86-64 | `rexglue init` + codegen sem erros de validação (sem `--force`); `genrex.exe` Debug linka | **concluída** 13/12 (T-016) |
| 4 Runtime | Boot nativo | Do entrypoint ao primeiro frame sem crash; imports usados implementados ou stubs registrados | **em andamento**: boot → logos → título → menu → 1ª fase sem crash (T-017); stubs mapeados em KNOWN_ISSUES |
| 5 Gráficos/áudio/controle | Saída correta | Menus renderizam como no Xenia; música/SFX; XInput com vibração | pendente |
| 6 Gameplay | Jogo além do menu | Movimento, câmera, combate, nanites/transformações, física PhysX, IA, checkpoints, cutscenes, chefes | pendente |
| 7 Campanha completa | Todas as missões | Matriz de missões 100% "concluída" com evidência; saves/checkpoints ok | pendente |
| 8 Melhorias PC | Opções seguras | Resoluções, janela/fullscreen/borderless, VSync, limite de FPS; FPS > original só se lógica não depender de frame rate | pendente |
| 9 Distribuição local | Release reproduzível | `dist/` com build Release; scripts de setup/config/codegen/build/install/run/diagnóstico/teste; documentação de uso | pendente |

## Critérios de conclusão (não alterar)

O projeto só está concluído quando **todos** valerem, com evidência:

- executável Windows x86-64 funcional, por recompilação estática do XEX original;
- não depende do Xenia como emulador externo;
- inicializa; menus, gráficos, áudio e controles funcionam;
- combate e habilidades funcionam;
- todas as missões da campanha verificadas e a campanha pode ser concluída;
- saves e checkpoints funcionam;
- sem crashes ou softlocks impeditivos conhecidos;
- build Release reproduzível;
- documentação de instalação e execução;
- resultados em `docs/TEST_REPORT.md`;
- revisão independente feita pelo Codex ou pelo Antigravity.

Melhorias gráficas opcionais (Fase 8) ficam documentadas à parte e não podem
comprometer a estabilidade.
