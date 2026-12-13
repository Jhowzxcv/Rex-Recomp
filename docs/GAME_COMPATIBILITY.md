# Compatibilidade do jogo

Matriz por missão: estado no Xenia Canary (referência) e no port. A lista de
missões será preenchida a partir dos dados do próprio jogo (arquivos de nível
e menu de seleção) na Fase 1 — não a partir de memória ou fontes secundárias.

Estados: `não testado` · `boot` · `jogável com defeitos` · `concluída` (só com
evidência: log + captura + save no fim da missão) · `bloqueada` (com o defeito
em `docs/KNOWN_ISSUES.md`).

## Subsistemas

| Subsistema | Xenia Canary | Port | Evidência |
|---|---|---|---|
| Boot / logos | **ok** (logos Virtuos/Activision/CN, créditos de middleware; ~60 s até o título) | **ok** — logos em Bink, aviso de auto-save, título em ~33 s (Debug) | T-015, T-017 |
| Menu principal | tela de título "Press START" ok; menu não testado | **ok** — New Game / Continue / Options (Game, Sound, Controls Layout) / Credits | T-015, T-017, T-021 |
| Vídeos / cutscenes | logos em Bink tocam | **ok** — logos e cutscene de abertura inteira em Bink | T-015, T-019 |
| Áudio (música, SFX, voz) | não testado | **som medido** (pico 0,65–1,0 na sessão do processo) | T-018 |
| Controle XInput / vibração | não testado | não testado | — |
| Saves / checkpoints | não testado | **ok** — save sobrevive entre sessões; morte → Restart no checkpoint | T-019 |
| Física (PhysX) | não testado | não testado | — |

## Missões

| # | Missão | Xenia Canary | Port | Evidência |
|---|---|---|---|---|
| 1 | Queda livre (tutorial "Use the Left Stick to move Rex and collect the Nanites") | não testado | **boot** (em teste) — cutscene, destroços, Boogie Pack, dano, morte e checkpoint funcionam, sem defeito observado; o fim da fase ainda não foi alcançado | T-017, T-019, T-021 |
| — | (demais missões: listar pelos dados do jogo) | | | |

## Referência externa

- Xenia master `3f817fb24` (2022, issue #1911): gameplay; o host fecha depois
  de pegar o Slam Cannon; saves funcionam.
