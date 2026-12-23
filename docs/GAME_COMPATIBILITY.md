# Compatibilidade do jogo

Matriz por missão: estado no Xenia Canary (referência) e no port. A lista vem dos
dados do próprio jogo (nomes internos dos níveis), na ordem em que ele os numera; a
descrição é o que se vê ao abrir cada um.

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
| `level_1` | Deserto | não testado | **boot** — 3 min de jogo | T-033, T-040 |
| `level_2` | Selva | não testado | **boot** — 3 min de jogo, com lutas | T-033, T-040 |
| `level_3` | Hotel | não testado | **boot** — 3 min de jogo, com lutas | T-033, T-040 |
| `level_4` | Base Providence (missão) | não testado | **boot** — 3 min de jogo | T-033, T-040 |
| `level_5` | Ruínas | não testado | **boot** — 3 min de jogo | T-033, T-040 |
| `level_7` | Floresta à noite | não testado | **boot** — 3 min de jogo, com lutas, morte e Restart | T-033, T-040 |
| `level_8` | Floresta de céu vermelho | não testado | **boot** — 3 min de jogo | T-033, T-040 |
| `action_1` | Queda livre (a missão 1) | não testado | **boot** — 3 min de jogo, morte e Restart | T-033, T-040 |
| `action_2` | Perseguição de moto | não testado | **boot** — 3 min de jogo, morte e Restart | T-033, T-040 |
| `action_3` | Segunda queda livre | não testado | **boot** — 3 min de jogo | T-033, T-040 |
| `hub_1` a `hub_5` | Base Providence entre as missões | não testado | **boot** — 3 min em cada | T-033, T-040 |

Repetido na versão com os patches 6 a 9 (T-037), com 1 amostra por pixel (T-042), com o patch 12 (T-045) e em 1,5× (T-046), com outros
roteiros, também sem crash. Os checkpoints do meio de `level_1` a `level_8` também abrem e rodam (T-045, T-048).
Nas linhas da T-033 cada missão foi aberta direto (D-025) e jogada por um roteiro de
comandos, sem crash e com imagem correta. Isso prova que ela abre e roda; **não** prova
que dá para terminá-la. `concluída` depende de jogar cada uma até o fim.

## Referência externa

- Xenia master `3f817fb24` (2022, issue #1911): gameplay; o host fecha depois
  de pegar o Slam Cannon; saves funcionam.
