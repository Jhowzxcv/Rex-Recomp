# Engenharia reversa

Fatos sobre o binário e o disco, sempre com a fonte. "Confirmado" exige
evidência verificada por mim (fonte primária ou leitura do próprio arquivo).

## Identidade do título

| Campo | Valor | Fonte / estado |
|---|---|---|
| Título | Generator Rex: Agent of Providence | — |
| Plataforma | Xbox 360 (também saiu para PS3, Wii, 3DS) | Antigravity (Wikipedia) — não verificado por mim |
| Desenvolvedora / Publicadora | Virtuos / Activision | enunciado do projeto |
| Title ID | `415608AD` | **confirmado** — `xenia-project/game-compatibility#1911` |
| GUID do Marketplace | `66acd000-77fe-1000-9115-d802415608ad` | **confirmado** — link na mesma issue |
| Media ID | desconhecido | ler do `default.xex` (`inspect_game.py`) |
| Versão do executável / XDK | desconhecido | idem (execution info + static libraries) |
| Discos | 1 | **confirmado** — Redump (ver abaixo) |
| Formato | XGD2, DVD-9, layerbreak 1913760 | **confirmado** — Redump |
| Serial / região | AV-2221, USA + Europe; idiomas en/fr/de/it/es | **confirmado** — Redump |
| Title updates / DLC | TU desconhecido; sem DLC (Antigravity) | verificar |

## Referência Redump (dump verificado do disco original)

Fonte: <http://redump.org/disc/56124/> (status "2 and more dumps from
original media [!]", última modificação 2025-11-29), lida em 2026-12-13.
É a referência para provar que uma imagem é idêntica ao disco de fábrica.

| Campo | Valor |
|---|---|
| XeMID | `AV222101W02X11` |
| DMI | `6ADEB72F`, `A0DF5A9E` |
| PFI | `40DCB18F` |
| SS | `D5766457`, `4FAB7D16` |
| Faixa 1 — setores | 3827488 |
| Faixa 1 — tamanho | 7838695424 bytes |
| CRC-32 | `3b085625` |
| MD5 | `303315dadb9d008255edfbb58050d6b3` |
| SHA-1 | `e40c236451e0bc4ea7d01a26a21c8f7fc385366b` |

Uma ISO "xiso" (só a partição do jogo, aparada) não bate com esses hashes
mesmo sendo íntegra; nesse caso a prova é o XEX (ver procedimentos).

## Tecnologia (hipóteses a confirmar na Fase 2)

- **PhysX:** **confirmado** como tecnologia do jogo pelo rótulo
  `tech-physics-physx` da issue #1911. Versão desconhecida.
- **Engine:** desconhecida. Hipótese: tecnologia própria da Virtuos (o jogo
  saiu para Wii/3DS, onde UE3 não roda). Não presumir.
- **Vídeo (Bink?), áudio (XACT/XMA/Wwise/FMOD?), UI (Scaleform?):**
  desconhecidos — verificar extensões dos arquivos do disco e bibliotecas
  estáticas do XEX.

## Comportamento conhecido no Xenia (issue #1911, Xenia master `3f817fb24`, 2022)

- Estado `state-gameplay`.
- O host do Xenia fechou depois de pegar o "Slam Cannon" (novo jogo, VSync
  desligado). Saves funcionaram. Não rodar em escala 2x/3x.
- Ponto de atenção para a Fase 6: reproduzir o momento do Slam Cannon no port
  e no Xenia Canary atual.

## Procedimentos

### Identificar os arquivos
```powershell
py -3.13 -I scripts\inspect_game.py assets               # pasta: todos os .xex + hashes de todos os arquivos
py -3.13 -I scripts\inspect_game.py assets\default.xex --json logs\default_xex.json
py -3.13 -I scripts\inspect_game.py C:\GenRexGame\jogo.iso   # confere GDFX e offset da partição
```
O parser segue as estruturas do SDK (`include/rex/kernel/types/xex.h`) e foi
testado com um XEX sintético (`tests/test_inspect_game.py`).

### Extrair ISO / contêiner
`rexglue vfs dump` extrai um contêiner (GDFX, STFS, SVOD) para uma pasta
(`docs/site/pages/reference/cli.md` do SDK). O runtime também aceita a ISO
direto em `--title.game_root`.

### Ghidra
`tools\ghidra\ghidraRun.bat`; instalar `tools\ghidra-extensions\*.zip`
(XEXLoaderWV) em File › Install Extensions. Projetos do Ghidra ficam fora do
Git (`*.gpr`, `*.rep/`).

## Pontos de atenção do SDK para este título (auditoria Codex, conferida)

- Funções sem entrada no `.pdata` e alcançadas só por ponteiro (vtables sem
  RTTI, callbacks) precisam ir em `[entrypoint.functions]`.
- Jump tables: busca para trás limitada a 64 instruções e 512 entradas; a issue
  #740 do SDK mostra tabelas cortadas por uma comparação não relacionada antes
  do `bctr` → corrigir com `[[entrypoint.switch_tables]]`.
- Instruções sem tradução geram `REX_UNIMPLEMENTED` e lançam exceção se
  executadas (`src/codegen/instruction_dispatch.cpp:562`).
- `[vector_math]` padrão `fast` (resultado difere do console em
  arredondamento/denormais); `exact` disponível por instrução — relevante para
  PhysX.
