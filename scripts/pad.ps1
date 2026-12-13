# Generator Rex Recompiled — autor: Jhowzxcv (https://github.com/Jhowzxcv)
<#
.SYNOPSIS
  Manda comandos ao controle virtual de um genrex.exe iniciado com run-game.ps1 -Live.

.DESCRIPTION
  Acrescenta linhas ao arquivo ao vivo (logs/live-input.txt). O driver "script" lê as
  linhas novas a cada 50 ms e agenda cada uma a partir daquele instante.
  Formas aceitas (várias separadas por ';'):
    A                     -> 0 0.2 press A          (botão; vários com +, ex.: LB+RB)
    A 1.5                 -> 0 1.5 press A          (segurar)
    stick L 0 32767 2     -> 0 2 stick L 0 32767    (analógico por 2 s)
    trigger R 255 1       -> 0 1 trigger R 255
    +0.5 0.2 press A      -> linha crua do formato do roteiro (docs/TESTING.md)

.EXAMPLE
  pwsh scripts/pad.ps1 "START; +1 0.2 press A"
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory, Position = 0)] [string] $Command,
    [string] $Live
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\lib\common.ps1"
if (-not $Live) { $Live = Join-Path (Get-GenRexRoot) 'logs\live-input.txt' }
$buttons = 'A','B','X','Y','START','BACK','LB','RB','LS','RS','UP','DOWN','LEFT','RIGHT','GUIDE'
$lines = foreach ($part in ($Command -split ';')) {
    $w = @($part.Trim() -split '\s+' | Where-Object { $_ })
    if (-not $w) { continue }
    $first = $w[0].ToUpper()
    if (@($first -split '\+' | Where-Object { $buttons -notcontains $_ }).Count -eq 0) {
        $dur = if ($w.Count -ge 2) { $w[1] } else { '0.2' }
        "0 $dur press $first"
    } elseif ($first -eq 'STICK' -and $w.Count -eq 5) {
        "0 $($w[4]) stick $($w[1].ToUpper()) $($w[2]) $($w[3])"
    } elseif ($first -eq 'TRIGGER' -and $w.Count -eq 4) {
        "0 $($w[3]) trigger $($w[1].ToUpper()) $($w[2])"
    } else {
        $part.Trim()
    }
}
# Escreve tudo de uma vez, com \n no fim, para o driver nunca ler meia linha.
[IO.File]::AppendAllText($Live, (($lines -join "`n") + "`n"))
$lines | ForEach-Object { Write-Host "-> $_" }
