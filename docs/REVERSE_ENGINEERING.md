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
| Media ID | `5C2E8DF3` | **confirmado** — execution info do `default.xex` (`inspect_game.py`) |
| Versão do executável | `0.0.0.2` (base `0.0.0.2`), disco 1/1 | **confirmado** — idem; bate com o "02" (versão base) do XeMID `AV222101W02X11` |
| XDK / compilador | XDK 2.0.20764.0 (XAPILIB, XBOXKRNL, D3D9, D3DX9, XAUDIO2 .9, XAPOBA, XMP, XNET, XWMAD, XGRAPHC, XMCORE, XMIC); LINK 10.0.11886, C1/C2 16.0.11886 (VS 2010) | **confirmado** — static libraries |
| Nome PE original | `EngineNative.exe` | **confirmado** — optional header ORIGINAL_PE_NAME |
| Imagem | base `0x82000000`, tamanho `0x01320000`, entry point `0x824499B8`, pilha padrão `0x80000`, TLS 64 slots | **confirmado** — headers |
| Importações | `xam.xex` 258 registros, `xboxkrnl.exe` 331 (versão `0x20511C00`, mínima `0x20351F00`) | **confirmado** — headers |
| Formato do XEX | cifra normal (varejo), compressão básica; região `0xFFFFFFFF`; mídia permitida `0x00000004` | **confirmado** — sem sinal de XEX descifrado/alterado |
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

## Cópia em uso (2026-12-13)

- **Arquivos usados:** pasta extraída de uma cópia de varejo de Xbox 360 (não
  é imagem de disco, então os hashes de disco do Redump não se aplicam). A
  identidade vem do XEX: Title ID, Media ID, versão base = XeMID, cifra de
  varejo intacta. Varredura de segurança aprovada (T-014). A procedência
  detalhada fica registrada só localmente, fora do Git.
- `assets/`: 178 arquivos, 3.922.300.919 bytes; inventário com SHA-256 em
  `logs/assets/files-20261213-134142.csv`.

| Arquivo | Tamanho | SHA-256 |
|---|---:|---|
| `default.xex` | 19.382.272 | `03388e089bd4f3c09fb89273f3a3b91885e4cc9041a26cfcfcf2267a75d17e92` |
| `Data.dat` | 1.001.784.114 | `85dd947f11c6b39c56e9251df2f59adc39c712cf485667193ecbedeb21ed4cf1` |
| `Data.pak` | 4.916.245 | `476c250da8afbb3e1d645fb6165d8276389f6a61c695d18da3bae11463c76cdc` |
| `charset.dds` | 1.048.704 | `a986c7f1c17ecf230778cf17a68948c8c248b92f875ae654ccb89e105e4b2c06` |
| `nxeart` (STFS PIRS, arte do painel) | 1.998.848 | `c4af2f26b1a5f73e8e39494f53399666644c0374dfa8e19ddc6aa57f4b55d971` |

Conteúdo do disco: `Movie/` 40 vídeos `.bik` (1,2 GB), `Sound/` 23 `.fsb`
comuns + 22 por idioma (English, French, German, Italian, Spanish),
`Data.dat` (pacote de dados de 955 MB), `Data.pak` (índice/boot; o cabeçalho
contém a string `boot_sta...`).

## Tecnologia (hipóteses a confirmar na Fase 2)

- **PhysX:** **confirmado** como tecnologia do jogo pelo rótulo
  `tech-physics-physx` da issue #1911. Versão desconhecida.
- **Engine:** desconhecida. Nome PE original `EngineNative.exe`. Hipótese:
  tecnologia própria da Virtuos (o jogo saiu para Wii/3DS, onde UE3 não roda).
  Não presumir.
- **Vídeo:** **Bink** — confirmado (40 arquivos `.bik`, assinatura `BIKi`).
- **Áudio:** **FMOD Ex** — confirmado pelo formato (`.fsb` com assinatura
  `FSB4`); o XEX também liga XAUDIO2/XAPOBA/XWMAD/XMCORE do XDK (FMOD no 360
  sai por XAudio2). Codec das amostras (XMA/PCM/ADPCM) a ver.
- **UI:** **Autodesk Scaleform** — confirmado pela tela de créditos de
  middleware do próprio jogo (Xenia, 13/12): "Uses Autodesk Scaleform ©2011",
  Bink ©1997-2011, FMOD ©1994-2011, PhysX ©2002-2011. Tudo ligado
  estaticamente no XEX (só as libs do XDK aparecem em STATIC_LIBRARIES).

## Importações do XEX e estado no Xenia (log de 13/12, canary `29311ddcd`)

- `xam.xex`: 129 funções, 28 não implementadas no Xenia; `xboxkrnl.exe`: 173,
  8 não implementadas. Lista completa por sessão em
  `logs/xenia/<sessão>/session.json` (`imports_unimplemented_in_xenia`).
- Não implementadas (36): rede/Live — `NetDll_WSA{CancelOverlappedIO,
  EventSelect,GetOverlappedResult,Recv,Send}`, `NetDll_XNet{Connect,
  GetBroadcastVersionStatus,GetConnectStatus,InAddrToServer,QosGetListenStats,
  QosLookup,ServerToInAddr,SetOpt,TsAddrToInAddr,UnregisterInAddr}`,
  `NetDll_getpeername`; UIs da Live — `XamShow{FriendRequest,Friends,GameInvite,
  GamerCardUIForXUID,MessageCompose,Messages,PlayerReview,Players,QuickChat,
  VoiceMail}UI`; outras — `XamContentInstall`, `XamReadString`,
  `MicDeviceRequest`, `RmcDeviceRequest`, `VdQuerySystemCommandBuffer`,
  `VdSetSystemCommandBuffer`, `XexUnloadImageAndExitThread`, e **SEH**:
  `RtlCaptureContext`, `RtlUnwind`, `__C_specific_handler`.
- **Ponto de atenção para a Fase 3/4:** o jogo importa o tratamento de
  exceções estruturado (`__C_specific_handler`, `RtlUnwind`). Se algum
  `__try/__except` for exercitado em jogo, o código recompilado precisa
  reproduzir o desvio para o handler — verificar o suporte do ReXGlue.

## Comportamento conhecido no Xenia (issue #1911, Xenia master `3f817fb24`, 2022)

- Estado `state-gameplay`.
- O host do Xenia fechou depois de pegar o "Slam Cannon" (novo jogo, VSync
  desligado). Saves funcionaram. Não rodar em escala 2x/3x.
- Ponto de atenção para a Fase 6: reproduzir o momento do Slam Cannon no port
  e no Xenia Canary atual.

## Save (2026-12-23)

`GREX/CONTENT.XML`: um XML sem compressão nem soma de verificação, preenchido com zeros até
100 KB. Os nomes são números (identificadores do motor), dentro de blocos (`Chunks`):

- **Missão aberta:** bloco `2570647147`, inteiro sem sinal `1203224168`. Valores vistos: 0 a 4 =
  `level_1` a `level_5`, 5 = `level_7`, 6 = `level_8`, 7 a 9 = `action_1` a `action_3`.
- **Checkpoint:** o único inteiro com sinal do bloco `1386402837`; o nome dele muda de missão
  para missão. Começa em 0 (na queda livre, em 1). Trocar o valor e usar "Continue" abre a
  missão nesse ponto: confirmado na selva, checkpoint 5.
- **Quantos existem,** pelos nomes nos dados do jogo: 8 na selva, 10 no hotel, 9 em `level_4`,
  `level_5` e `level_7`, 13 em `level_8`, 10 no deserto (0 a 9, confirmado na T-048) e um em cada base. A contagem é
  por nome e pode passar do que existe: em `level_4` e `level_7` o número 8 fecha o jogo na
  carga, como um número inventado. O erro é a leitura de um ponteiro inválido, sempre dentro de
  `sub_830F1A40`: às vezes em `sub_83017798`, às vezes em `sub_830DEF10`, conforme o que houver
  na memória depois da lista. Nas duas missões os válidos são 0 a 7.

## Pausa e menus em Flash (2026-12-23)

- **Quem pausa:** `BehaviourMenuManager` (vtable `0x8212A2B4`; bytes `+1C` "pausar o jogo" e
  `+1D` "pausar o relógio da interface"). Entra por `sub_830E68C0`, sai por `sub_830E6838`.
- **Relógios:** o gerenciador (ponteiro em `0x8324BA1C`) tem 5 relógios de 0x1C bytes: `+4` tempo,
  `+8` passo, `+C` escala, `+10` escala guardada, `+14` pausado, `+18` contador de pausas. Pausar é
  `sub_82F1F2C8`, retomar é `sub_82F1F260`. Na pausa param o do jogo e o das sequências de
  botões; o da interface continua.
- **Comandos para o Flash:** `sub_823A2B88` põe na fila; `sub_82F40060` manda as teclas ao filme com
  o foco, registrado por `sub_82F40188` e retirado por `sub_82F400F0`.
- **Respostas do Flash:** saem na thread de desenho 2D, por `sub_823A0278`, que chama o ouvinte do
  filme com um nome e um argumento. Quatro ouvintes guardam os dois em listas separadas (nomes em
  `+4`, argumentos em `+14`), sem trava, e a thread do jogo olha o primeiro item a cada quadro:

  | Ouvinte | Guarda | Lê | Retira o primeiro | Posição no dono |
  |---|---|---|---|---|
  | `FlashCallback` (pausa, opções, evolução, avisos) | `sub_830AF5A0` | método `+4C` de cada menu | `sub_83041130` | `+1C` |
  | `StartMenuFlashCallback` ("Press START") | `sub_8303A798` | `sub_83020E50` | `sub_83018AA8` | `+2C` |
  | `MainMenuFlashCallback` (menu principal) | `sub_830AA828` | `sub_830AABE0` | `sub_8303C7F0` | `+58` |
  | `BuildSelectionFlashCallback` (troca de poder) | `sub_830AE530` | `sub_830BEBE8` | `sub_83041088` | `+80` |

  Os dois primeiros retiram um item no fim da leitura mesmo quando não leram nada: a causa do P-006
  e do P-009 (D-036). `CheckpointFlashCallback` e `WorldMapFlashCallback` guardam só um valor, sem
  listas.
- **Linha do tempo de uma pausa normal:** START; 0,2 s, `loadComplete`; 0,3 s, som de abrir; A
  antes de ~1,33 s é ignorado, depois disso é aceito (som de confirmar e de fechar); 0,55 s mais
  tarde o filme responde `select:0`; ~0,1 s depois o jogo volta.

## Vídeos em Bink (2026-12-23)

- `assets/Movie/*.bik`, 1280x720 a 20 quadros por segundo. O título usa quatro: `GRex_MainMenu` (595
  quadros), `_1` (55), `_2` (540, o que se repete no menu) e `_3` (74).
- Cada vídeo aberto aloca dois quadros que se alternam, cada um com três planos separados: brilho
  (`0xE1000` bytes) e duas cores (`0x44000` cada). Fechar um vídeo e abrir o próximo devolve os mesmos
  endereços, o que expôs o P-010 (D-037).
- `sub_83180C58` é o `BinkDoFrameAsync`, `sub_831809B8` a decodificação na outra thread e
  `sub_8317A458` o registro dos planos, chamado pelo jogo em `sub_82E62210`.

## Procedimentos

### Identificar os arquivos
```powershell
py -3.13 -I scripts\inspect_game.py assets               # pasta: todos os .xex + hashes de todos os arquivos
py -3.13 -I scripts\inspect_game.py assets\default.xex --json logs\default_xex.json
py -3.13 -I scripts\inspect_game.py game\jogo.iso   # confere GDFX e offset da partição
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
