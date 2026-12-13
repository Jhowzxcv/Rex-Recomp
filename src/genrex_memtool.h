// Generator Rex Recompiled — autor: Jhowzxcv (https://github.com/Jhowzxcv)
// genrex - ferramenta de memória para testes (busca/filtro/congelamento de valores do jogo).
//
// Só existe para testes de cobertura (ex.: congelar a vida do Rex e atravessar fases);
// nada roda sem um comando "mem ..." vindo do modo ao vivo do driver "script".
// Comandos e fluxo de uso: docs/TESTING.md § Ferramenta de memória.
#pragma once

#include <string_view>

namespace genrex::memtool {

/** Executa um comando "mem ..." (sem o "mem"). Escreve o resultado no log. */
void Command(std::string_view args);

/** Reaplica os valores congelados. Chamado a cada leitura do controle virtual. */
void ApplyFreezes();

}  // namespace genrex::memtool
