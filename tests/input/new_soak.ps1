# Rex-Recomp — autor: Jhowzxcv (https://github.com/Jhowzxcv)
<#
.SYNOPSIS
  Gera um roteiro de resistência em jogo: abre a missão (a do save, ou GENREX_MISSION) e
  varia movimento, câmera, pulo e ataques por N minutos. Cai, morre e volta ao checkpoint sozinho. A cada
  40 s aperta START, A, A: na tela de título isso retoma o jogo; em jogo, pausa e volta.
.PARAMETER Out      Roteiro gerado (padrão logs/soak-fase1.txt).
.PARAMETER Minutes  Duração em jogo (padrão 20).
.PARAMETER Seed     Semente: a mesma semente gera o mesmo roteiro.
#>
[CmdletBinding()]
param([string] $Out, [double] $Minutes = 20, [int] $Seed = 1)
$ErrorActionPreference = 'Stop'
if (-not $Out) { $Out = Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'logs\soak-fase1.txt' }
$random = [Random]::new($Seed)
$pick = { param($list) $list[$random.Next($list.Count)] }
$sticks = '0 32000', '22000 22000', '32000 0', '-22000 22000', '-32000 0', '22000 -22000', '0 -32000', '-22000 -22000'
$buttons = 'X', 'X', 'Y', 'A', 'A', 'B', 'A+X', 'RB', 'LB'
$lines = [Collections.Generic.List[string]]::new()
# Abertura igual à do perf_mission.txt; depois de "mission", os tempos contam da carga.
$lines.AddRange([string[]]@('30 0.3 press START', '35 0.3 press START', '40 0.3 press START', '45 0.3 press A', 'mission'))
$start = 17.0
# Dentro de aspas o PowerShell escreve números com ponto decimal em qualquer idioma.
for ($t = $start; $t -lt $start + 60 * $Minutes; $t += 4) {
    if ($t -gt $start -and ($t - $start) % 40 -eq 0) {
        # Sem direcional: em menu, ele mudaria a opção escolhida.
        $lines.AddRange([string[]]@("$($t + 0.5) 0.2 press START", "$($t + 1.8) 0.2 press A", "$($t + 3) 0.2 press A"))
        continue
    }
    $lines.Add("$t 3.5 stick L $(& $pick $sticks)")
    if ($random.Next(3) -eq 0) { $lines.Add("$t 1.5 stick R $(& $pick @('20000 0', '-20000 0'))") }
    if ($random.Next(5) -eq 0) { $lines.Add("$t 2 trigger $(& $pick @('L', 'R')) 255") }
    foreach ($i in 0..3) { $lines.Add("$([Math]::Round($t + 0.5 + 0.8 * $i, 1)) 0.2 press $(& $pick $buttons)") }
}
[IO.File]::WriteAllLines($Out, $lines)
Write-Host "$Out ($($lines.Count) eventos, $Minutes min em jogo)"
