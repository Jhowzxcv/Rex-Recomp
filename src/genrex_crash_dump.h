// Rex-Recomp — autor: Jhowzxcv (https://github.com/Jhowzxcv)
// Dump automático no crash (D-017): minidump com a memória inteira do processo
// (memória do guest e pilhas de todas as threads), gravado em app.log_root antes
// do relatório do runtime. Leitura: scripts/read_crash_dump.py.
#pragma once

namespace genrex {

// Instala o filtro de exceção não tratada. Chamar depois do runtime instalar o
// dele (em OnRun), para gravar o dump antes do relatório e da caixa de diálogo.
// GENREX_CRASH_DUMP=0 desliga. Guarda os 3 dumps mais recentes.
void InstallCrashDump();

// Crash de teste (comando "crash" do modo ao vivo do driver de entrada): o
// próximo hook numa thread do jogo lê o endereço guest 0, como um crash real.
void RequestCrashTest();
bool TakeCrashTestRequest();

}  // namespace genrex
