# Roteiro de playtest (campanha)

Para fechar a matriz de `docs/GAME_COMPATIBILITY.md` com evidência. Jogue pelo
`jogar.bat` (tela cheia, controle) ou `jogar.bat -Windowed`. Cada sessão grava o
log e o `run.json` (crash, chamadas não implementadas, erros) em
`logs/run/<data-hora>-Release/` — não precisa copiar nada, eu leio de lá.

## Ordem das fases (nomes internos dos dados do jogo)

| # | Fase | Nome interno |
|---|---|---|
| 0 | Queda livre + Boogie Pack (abertura) | `lvl_action-sequence_01` |
| 1 | Missão 1 | `lvl_mission_01` (+ `_six`) |
| — | Providence (hub) | `lvl_hub_1st` … `lvl_hub_5th` |
| 2 | Missão 2 | `lvl_mission_02` |
| 3 | Missão 3 | `lvl_mission_03` |
| 4 | Missão 4 | `lvl_mission_04` |
| 5 | Missão 5 | `lvl_mission_05` (caverna de lixo, naufrágio) |
| — | Sequência de ação 2 | `lvl_action-sequence_02` |
| 7 | Missão 7 | `lvl_mission_07` (parque, ilhas, labirinto, chefe Breach) |
| 8 | Missão 8 | `lvl_mission_08` |

A ordem exata e os nomes de tela vêm do próprio jogo — anote o nome que aparece.

Dica da abertura (testada aqui): no trecho do Boogie Pack, as minas vermelhas
perseguem o Rex — rebata com **X** (soco) quando acenderem; cada mina rebatida
dá nanites. Só desviar não basta.

## Em cada fase, observar

- carrega e termina (cutscene final / tela de resultado / próxima fase);
- combate (ataques leve/pesado, bloquear/desviar), builds de nanites (Smack
  Hands, BFS, Slam Cannon, Boogie Pack, Omega), menu de evolução (BACK);
- chefes e QTEs (botões na tela);
- checkpoint: morrer de propósito uma vez e conferir que volta ao checkpoint;
- save: sair pelo menu de pausa e voltar com Continue;
- som (música, efeitos, vozes) e vídeos;
- qualquer travada, queda de quadros, gráfico errado (textura faltando, cor
  errada), som cortado — anotar o momento (hora do relógio basta).

## Como me passar

Uma linha por problema: hora aproximada, fase, o que aconteceu. Se o jogo
fechar sozinho, só diga a hora: o crash fica no log da sessão, junto com um dump
completo do momento da falha (`genrex_crash_*.dmp`, D-017). Pode fechar a caixa
"genrex crashed" — o dump já foi gravado antes dela aparecer.
