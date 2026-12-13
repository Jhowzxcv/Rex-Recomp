// Generator Rex Recompiled — autor: Jhowzxcv (https://github.com/Jhowzxcv)
// genrex - driver de entrada "script": um controle virtual dirigido por um roteiro.
//
// Serve para testes reprodutíveis sem teclado nem controle físico (menus, missões,
// regressões). Selecionado com --hid.drivers=script (sozinho, para o roteiro ser o
// usuário 0) e --hid.background_input=true (a janela pode ficar sem foco).
// O roteiro vem do arquivo em GENREX_INPUT_SCRIPT. Formato: docs/TESTING.md.
#pragma once

#include <rex/module.h>

namespace genrex {

/** Módulo de código que registra o driver de entrada "script" (rex::DriverType::kInput). */
rex::IModule& ScriptInputModule();

}  // namespace genrex
