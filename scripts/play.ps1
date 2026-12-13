# Generator Rex Recompiled — autor: Jhowzxcv (https://github.com/Jhowzxcv)
<#
.SYNOPSIS
  Joga o port com controle de verdade, em tela cheia, guardando log e diagnóstico.

.DESCRIPTION
  Usa o build otimizado (Release se existir, senão RelWithDebInfo), os saves de
  saves/user e os controles físicos (SDL3 + XInput) e o teclado. Ao fechar o jogo,
  o resumo (crash, chamadas não implementadas, erros) fica em
  logs/run/<data-hora>-<config>/run.json — é o que eu leio para corrigir problemas.
  Teclas do runtime: F3 sobreposição de debug (FPS), F4 configurações, F7 conquistas.

.PARAMETER Windowed  Janela 1280x720 em vez de tela cheia.
#>
[CmdletBinding()]
param([switch] $Windowed)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$config = if (Test-Path (Join-Path $root 'out\build\win-amd64\Release\genrex.exe')) { 'Release' } else { 'RelWithDebInfo' }
# Teclado como controle (hid.mnk_mode; o SDK o deixa desligado). Com um controle
# conectado, os dois se somam no usuário 0.
$runArgs = @{ Config = $config; RealPads = $true; Extra = @('--hid.mnk_mode=true') }
if (-not $Windowed) { $runArgs.Fullscreen = $true }
& (Join-Path $PSScriptRoot 'run-game.ps1') @runArgs
exit $LASTEXITCODE
