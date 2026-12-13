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
| Boot / logos | **ok** (logos Virtuos/Activision/CN, créditos de middleware; ~60 s até o título) | não testado | T-015 |
| Menu principal | tela de título "Press START" ok; menu não testado | não testado | T-015 |
| Vídeos / cutscenes | logos em Bink tocam | não testado | T-015 |
| Áudio (música, SFX, voz) | não testado | não testado | — |
| Controle XInput / vibração | não testado | não testado | — |
| Saves / checkpoints | não testado | não testado | — |
| Física (PhysX) | não testado | não testado | — |

## Missões

| # | Missão | Xenia Canary | Port | Evidência |
|---|---|---|---|---|
| — | (a preencher na Fase 1) | | | |

## Referência externa

- Xenia master `3f817fb24` (2022, issue #1911): gameplay; o host fecha depois
  de pegar o Slam Cannon; saves funcionam.
