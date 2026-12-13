# Problemas conhecidos

## Defeitos abertos do port

Nenhum ainda (não há build).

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

## Problemas conhecidos no Xenia (referência)

- Issue #1911: o host do Xenia fecha depois de pegar o Slam Cannon; não usar
  escala 2x/3x. Saves funcionam.
