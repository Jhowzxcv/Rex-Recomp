# Problemas conhecidos

## Defeitos abertos do port

| # | Sintoma | Estado / próximo passo |
|---|---|---|
| P-001 | GPU: "Texture fetch constant ... has invalid type" (8× no boot) — o Xenia do proprietário usa `gpu_allow_invalid_fetch_constants = true` | boot comparado com o Xenia (que usa a opção ligada): idêntico (T-020); conferir em fases |
| P-002 | `no mount covers 'ShaderDumpxe:\CompareBackEnds'`, `game:\autoexec_commands.txt` e `GAME:\Revision.ini` não existem | inofensivo (caminhos de depuração do jogo; o Xenia também não os tem); `autoexec_commands.txt` pode servir para testes de missão |
| P-004 | Windows 11 com o Controle Inteligente de Aplicativos ligado recusa os executáveis compilados localmente (`0xC0E90002`, `STATUS_SYSTEM_INTEGRITY_POLICY_VIOLATION`) | limitação do Windows, sem exceção por arquivo; assinar não resolve (cada um compila os seus). O setup detecta e para antes de compilar (D-020); contorno: desligar o recurso (`docs/INSTALL.md`, "Problemas comuns") |
| P-003 | Crash da thread de render depois de lutas (`sub_82FC8590`, `sub_8225BFC8`), precedido de `DeliverAPCs: normal_routine 00000034 not found` | causa corrigida (D-016, T-023): APC falso vindo do XOVERLAPPED não inicializado das conquistas; aguarda confirmação em luta no playtest. Se voltar, o log mostra "espera alertável interrompida por APC" |
| P-005 | Os shaders não reproduzem "zero × infinito = zero" quando o infinito vem de fora do shader (vértice, constante ou textura de ponto flutuante) (D-022, D-029) | nenhum caso encontrado (T-028, T-036). Sintoma seria um pixel ou objeto preto/piscando; conferir com `exact_pixel_shader_math = true` e `exact_vertex_shader_math = true` em `[gpu.xenos]` do `genrex.toml` (bem mais lento) |
| P-006 | O menu principal às vezes não aparece depois do "Press START": o fundo segue animado, o controle é lido, mas as opções ("New Game", "Continue"…) não surgem | 2 vezes em 569 aberturas com roteiro (2026-12-23), as duas com outros jogos na mesma placa. Contorno: fechar e abrir. O que o dump da segunda mostrou: o jogo passou pelo seletor de armazenamento e leu o save até o fim (fila da thread de save vazia, nenhuma espera pendente do sistema), e o vídeo de fundo ainda é o do menu, então "Continue" não chegou a ser aceito; só a animação do menu (Flash) não avançou. Descartado: START repetido no instante em que o título aparece (3 tentativas, menu normal). Os testes de missão gravam agora as chamadas ao sistema e a tela aos 43 e 47 s, além do dump, para mostrar o passo exato na próxima vez |
| P-007 | Se um efeito que os testes não viram ler a profundidade da cena, o primeiro quadro dele usa uma profundidade de até 15 quadros atrás (D-031) | nenhum caso nas 15 missões e bases (T-039, T-040). Sintoma seria um efeito deslocado por um instante ao começar; o log avisa com "is some frames old". Conferir com `skip_unread_resolves = false` em `[gpu.xenos]` do `genrex.toml` |
| P-008 | Só na resolução interna 1,5×: uma cópia de imagem que não passe pelos caminhos diretos é pulada (D-035) | em `level_4`, `hub_1`, `hub_3`, `hub_4` e `hub_5` acontece uma vez, 2 a 4 s depois da carga, quando o jogo copia um alvo que ainda não desenhou; nada aparece na tela. Nas outras 10, nenhum caso. O log avisa com "resolution_scale_three_quarters". Contorno, se um efeito sumir: usar 1× ou 2× |
| P-009 | O jogo pode ficar preso ao pausar no meio de uma luta: a cena escurece e congela, mas o painel de pausa não aparece; o controle é lido e nada responde | 3 vezes nos testes de fundo (2026-12-23), todas na queda livre (`action_1`), com botões de luta logo antes do START e o A apertado 1,3 s depois dele: o instante em que o painel termina de abrir. Contorno: fechar e abrir; o checkpoint fica salvo. **É a pausa, não a tela de morte** (correção da T-045): nos dois casos com dump, os relógios da cena estão pausados desde o START e o da interface segue andando. Repetir a condição não bastou: 699 pausas automáticas, 344 delas com luta, sem nenhuma presa (T-048). Causa em aberto; parente provável do P-006, porque nos dois quem para é o menu em Flash. O teste de resistência pede o dump sozinho quando a imagem para |

## Casos inalcançáveis transformados em armadilha (D-014)

| Função | bctr | Caso | Prova |
|---|---|---|---|
| `sub_824D6108` | `0x824D6234` | 13 → `__builtin_trap()` | alvo era o retorno do `bl` em `sub_824D6430` (quadro de 96 bytes vs 192); ver `config/switch_tables.toml` |

## Stubs temporários do projeto

Nenhum. Todo stub que o projeto adicionar entra aqui com: export/função,
arquivo, comportamento, motivo, e quando será substituído.

## Stubs/limitações do ReXGlue v0.14.0 que podem nos afetar

Da auditoria do Codex (`logs/agents/codex-phase0-sdk-audit.md`), com amostra
conferida por mim. Confirmar se o jogo chama cada um na Fase 4.

| Área | Export / ponto | Estado no SDK | Arquivo |
|---|---|---|---|
| Saves | `XamContentFlush` | stub: devolve sucesso sem gravar | `src/xam/xam_content.cpp:53` |
| Saves | `XamContentOpenFile`, `XamContentResolve` | stub: arquivo não encontrado | `src/xam/xam_content.cpp:295` (conferido) |
| Saves | `XamContentInstall/MountPackage/GetAttributes/FlushPackage` | stub (só log) | `src/kernel/xam/xam_stub.cpp:1054` |
| Perfil | `XamShowSigninUI` | parcial: notifica sem mostrar UI | `src/xam/xam_user.cpp:434` |
| Perfil | `XamShowSigninUIEx/UIp`, `XamUserLogon/LogonEx` | stub | `src/kernel/xam/xam_stub.cpp` |
| Arquivos | `NtDeleteFile`, `NtWriteFileGather`, `NtCancelIoFile(Ex)` | stub (só log) | `src/kernel/xboxkrnl/xboxkrnl_io.cpp:1181` |
| Áudio | `XAudioEnableDucker`, `XAudioRenderDriverInitialize/Lock`, `XAudioSubmitDigitalPacket` | stub | `src/kernel/xboxkrnl/xboxkrnl_audio.cpp:44,132` |
| Vídeo | `XGetVideoCapabilities`, `VdInitializeScaler` | stub | `src/xam/xam_video.cpp`, `xboxkrnl_video.cpp` |
| Threads | `KeAlertThread`, `KeSetPriorityThread`, `XamCreateThread` | stub | `xboxkrnl_threading.cpp:1724,1748`, `xam_stub.cpp:24` |
| CPU | `sc`, `rfi`, TLB, `mfspr/mtspr` genéricos, string load/store; VMX128 `lvsl128`, `lvsr128`, `lvlxl128`, `lvrxl128`, `stvxl128`, `stvrxl128` | sem tradução → `REX_UNIMPLEMENTED` | `src/codegen/instruction_dispatch.cpp:562` |

`REX_STUB` registra no log e não altera `r3` (o retorno fica com o que estava
no registrador) — `include/rex/ppc/hook.h:80` (conferido).

## Importações do jogo que o SDK não implementa (2026-12-13)

`py -3.13 -I scripts/import_status.py logs/xenia/<sessão>/xenia.log --md logs/imports-status.md`
cruza as 302 importações do `default.xex` (tabela do log do Xenia) com o
código do SDK. Resultado: 259 implementadas, 41 stubs, 2 variáveis não
preenchidas. Cada uma só vira defeito do port se o jogo depender dela; validar
na Fase 4 com o log `unimplemented:` do runtime.

| Grupo | Importações | Estado no SDK | Risco para o jogo |
|---|---|---|---|
| **SEH** | `RtlCaptureContext`, `RtlUnwind`, `__C_specific_handler` | só registram "unimplemented" (`xboxkrnl_rtl.cpp:717-727`) | **baixo** (reavaliado 13/12): o SDK não despacha exceções do guest pelos handlers dele; numa falha de hardware o processo para de qualquer jeito (com `generate_exception_handlers` só rodam os `__finally` e a falha é relançada — `codegen/generated-code.md` § Exception Scopes). Só importa num caminho já fatal; nenhuma falha do jogo em 27 execuções |
| Vídeo | `VdQuerySystemCommandBuffer`, `VdSetSystemCommandBuffer` | stub (`xboxkrnl_video.cpp:56,67`) | médio: buffer de comandos do sistema; ver se o jogo usa o valor devolvido |
| Variáveis | `KeDebugMonitorData` (0x59), `KeCertMonitorData` (0x266) | sem `SetVariable` → endereço 0 | médio: o jogo pode ler o ponteiro (detecção de depurador) |
| Conteúdo | `XamContentResolve` (só log), `XamContentInstall`, `XamContentLaunchImage` | stub | médio para saves (`XamContentResolve`) |
| Rede/Live | 17 `NetDll_*` (WSARecv/Send/EventSelect, XNet Connect/QoS/Key…), `XamShow*UI` (13), `XamReadString` | stub | baixo: jogo sem modo online conhecido |
| Periféricos | `MicDeviceRequest`, `RmcDeviceRequest` | stub | baixo |

## Problemas conhecidos no Xenia (referência)

- Issue #1911: o host do Xenia fecha depois de pegar o Slam Cannon; não usar
  escala 2x/3x. Saves funcionam.
