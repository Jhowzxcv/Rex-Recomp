# Testes do port

## Testes próprios

| Comando | O que cobre |
|---|---|
| `py -3.13 -I -m unittest discover -s tests -v` | scripts Python (inspeção, codegen, importações, checagem do código gerado) |
| `pwsh -NoProfile -File tests/test_prepare_assets.ps1` | extração/cópia dos arquivos do jogo com ISO sintética |
| `pwsh -NoProfile -File tests/run_cpp_tests.ps1` | código C++ próprio sem o jogo (analisador do roteiro de entrada) |

## Roteiro de entrada (controle virtual "script")

Para rodar o jogo sem teclado nem controle físico — testes de menu, de missão e de
regressão — o projeto tem um driver de entrada próprio (`src/genrex_input_script.cpp`),
registrado como módulo de código no `main.cpp`. Ele cria um controle de Xbox 360
virtual, sempre conectado, que segue um roteiro com tempos.

```powershell
pwsh scripts/run-game.ps1 -InputScript tests/input/boot_to_menu.txt -Seconds 60
```

`-InputScript` define `GENREX_INPUT_SCRIPT`, passa `--hid.drivers=script` (só o
controle virtual: controles físicos e teclado ficam de fora, então o roteiro é o
usuário 0) e `--hid.background_input=true` (a janela pode ficar sem foco). Cada
evento aparece no log do runtime como `script: t=12.00s linha 3: ...`.

Uma linha por evento: `<início_s> <duração_s> <ação> [argumentos]`, `#` comenta.

| Ação | Argumentos | Exemplo |
|---|---|---|
| `press` | botões separados por `+`: `A B X Y START BACK LB RB LS RS UP DOWN LEFT RIGHT GUIDE` | `10 0.2 press START` |
| `stick` | `L` ou `R`, `x`, `y` (−32768..32767; y positivo = cima) | `20 3 stick L 0 32767` |
| `trigger` | `L` ou `R`, pressão 0..255 | `25 1 trigger R 255` |

- O início é em segundos desde que o driver iniciou (boot do jogo), ou relativo ao
  início do evento anterior com `+` (`+1.5 0.2 press A`).
- O intervalo ativo é `[início, início + duração)`. Eventos simultâneos combinam:
  botões somam; eixo e gatilho ficam com o último evento ativo da lista.
- Erro no roteiro impede o driver de iniciar (a mensagem vai para o log) — nunca
  roda um roteiro pela metade.
- Os tempos dependem da velocidade do boot; roteiros longos devem ter folga e ser
  conferidos com capturas de tela.
