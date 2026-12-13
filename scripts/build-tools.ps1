# Generator Rex Recompiled — autor: Jhowzxcv (https://github.com/Jhowzxcv)
<#
.SYNOPSIS
  Compila as ferramentas de teste próprias (tools-src/*.cpp) em out/tools/ com o Clang do VS.

.DESCRIPTION
  audio_peak.exe — pico de áudio das sessões de um processo (Core Audio), prova de que o
  jogo emite som sem depender de alguém ouvir. Código 0 = todas compilaram.
#>
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\lib\common.ps1"
$Root = Get-GenRexRoot
$null = Enter-GenRexDevShell -Jobs 1
$out = Join-Path $Root 'out\tools'
New-Item -ItemType Directory -Force -Path $out | Out-Null
$fail = 0
foreach ($src in Get-ChildItem (Join-Path $Root 'tools-src') -Filter '*.cpp') {
    $exe = Join-Path $out ($src.BaseName + '.exe')
    & clang++ -std=c++20 -O2 -Wall -Wextra -Werror $src.FullName -o $exe -lole32 -luuid
    if ($LASTEXITCODE -ne 0) { Write-Host "[FALHA] $($src.Name)" -ForegroundColor Red; $fail++ } else { Write-Host "[ok] $exe" }
}
exit ([int]($fail -gt 0))
