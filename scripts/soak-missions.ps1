# Rex-Recomp — autor: Jhowzxcv (https://github.com/Jhowzxcv)
<#
.SYNOPSIS
  Teste de resistência por missão, de fundo: abre cada missão direto (GENREX_MISSION),
  joga N minutos com comandos variados e anota crash, erros novos e FPS.
.DESCRIPTION
  Cada missão roda numa cópia do save (saves/soak-<Tag>), com o roteiro de
  tests/input/new_soak.ps1. O resultado vai para logs/soak/<data-hora>-<Tag>.json;
  as capturas ficam na pasta de cada execução. Duas instâncias com -Tag diferente
  podem rodar juntas.
.PARAMETER SaveFrom  Save do começo da campanha (com "Continue" abrindo a queda livre).
.PARAMETER Missions  Missões a testar (padrão: todas; docs/TESTING.md § Abrir uma missão direto).
.PARAMETER Checkpoints  Checkpoints a testar em cada missão, em vez do começo dela. A
                     missão é aberta uma vez para criar o save, e cada checkpoint parte dele.
.PARAMETER Minutes   Duração em jogo de cada missão ou checkpoint (padrão 5).
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $SaveFrom,
    [string[]] $Missions = @('level_1', 'level_2', 'level_3', 'level_4', 'level_5', 'level_7', 'level_8',
        'action_1', 'action_2', 'action_3', 'hub_1', 'hub_2', 'hub_3', 'hub_4', 'hub_5'),
    [int[]] $Checkpoints = @(),
    [double] $Minutes = 5,
    [int] $Seed = 1,
    [int] $Adapter = -1,
    [uint64] $Affinity = 0,
    [string] $Exe,
    [string] $Tag = 'a',
    [string[]] $Extra = @('--gpu.vsync=false')
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\lib\common.ps1"
$root = Get-GenRexRoot
$source = (Resolve-Path -LiteralPath $SaveFrom).Path
$saves = Join-Path $root "saves\soak-$Tag"
$outFile = Join-Path (Get-GenRexLogDir 'soak') "$(Get-GenRexStamp)-$Tag.json"
# Até ~60 s de abertura; na placa integrada em resolução maior ela demora mais.
$seconds = [int](80 + 60 * $Minutes)
# 43 e 47 s: o menu antes e depois do "Continue" do roteiro (P-006).
$captures = @(43, 47) + @(for ($t = 60; $t -lt $seconds; $t += 60) { $t }) + ($seconds - 3)
$results = @()

# Roda o jogo escondido e devolve a pasta da execução. Sem $Mission, o "Continue" abre o
# que estiver no save.
function Invoke-SoakRun([string] $Mission, [string] $Script, [int] $Seconds, [int[]] $CaptureAt) {
    # "debug" registra as chamadas ao sistema: se o menu travar (P-006), o log mostra em que passo.
    $run = @{ Config = 'Release'; Hidden = $true; Adapter = $Adapter; Affinity = $Affinity; InputScript = $Script
        Seconds = $Seconds; Saves = $saves; LogLevel = 'debug'
        Extra = $Extra + '--genrex.log_fps=10' + "--app.cache_root=$root\saves\soak-$Tag-cache" }
    if ($CaptureAt) { $run.CaptureAt = $CaptureAt; $run.DumpFrozen = $true }
    if ($Exe) { $run.Exe = $Exe }
    if ($Mission) { $env:GENREX_MISSION = $Mission }
    try { $output = & "$PSScriptRoot\run-game.ps1" @run *>&1 | ForEach-Object { "$_" } } finally { $env:GENREX_MISSION = $null }
    ($output | Select-String '^run : (.+)$').Matches[0].Groups[1].Value
}

function Reset-SoakSave([string] $From) {
    if (Test-Path -LiteralPath $saves) { Remove-Item -LiteralPath $saves -Recurse -Force }
    if ($From) { Copy-Item -LiteralPath $From -Destination $saves -Recurse }
}

$steps = @(foreach ($mission in $Missions) {
        if ($Checkpoints) { foreach ($point in $Checkpoints) { , @($mission, $point) } } else { , @($mission, $null) }
    })
$opened = $null
foreach ($step in $steps) {
    $mission, $point = $step
    if ($null -eq $point) {
        Reset-SoakSave $source
    } else {
        $base = "$saves-missao"
        if ($opened -ne $mission) {
            Reset-SoakSave $source
            # A abertura de level_8 é longa, e o checkpoint só entra no save depois dela.
            Invoke-SoakRun $mission (Join-Path $root 'tests\input\perf_mission.txt') 130 | Out-Null
            if (Test-Path -LiteralPath $base) { Remove-Item -LiteralPath $base -Recurse -Force }
            Copy-Item -LiteralPath $saves -Destination $base -Recurse
            $opened = $mission
        }
        Reset-SoakSave
        $output = & py -3.13 -I -X utf8 "$PSScriptRoot\save_checkpoint.py" $base --set $point --out $saves 2>&1
        if ($LASTEXITCODE) { Write-Host "$mission checkpoint ${point}: $output"; continue }
    }
    $script = Join-Path (Get-GenRexLogDir 'soak') "roteiro-$Tag.txt"
    & (Join-Path $root 'tests\input\new_soak.ps1') -Out $script -Minutes $Minutes -Seed ($Seed++) | Out-Null
    $dir = Invoke-SoakRun $(if ($null -eq $point) { $mission }) $script $seconds $captures
    $json = Get-Content -LiteralPath (Join-Path $dir 'run.json') -Raw | ConvertFrom-Json
    $log = Get-ChildItem -LiteralPath $dir -Filter *.log | Get-Content
    # Só depois da carga da missão: o menu roda muito mais rápido e estragaria a média.
    $loaded = $false
    $fps = @(foreach ($line in $log) {
            if ($line -match 'carregando a missão') { $loaded = $true }
            elseif ($loaded -and $line -match ' fps: ([\d.]+)') { [double]::Parse($Matches[1], [cultureinfo]::InvariantCulture) }
        }) | Select-Object -Skip 2 | Sort-Object
    $results += [pscustomobject]@{
        mission = $mission; checkpoint = $point; run = Split-Path $dir -Leaf; exit = $json.exit_code; seconds = $json.seconds
        opened = $loaded; crashed = $json.diagnostics.crashed; frozen = $json.frozen
        errors = @($json.diagnostics.errors | Where-Object { $_ -and $_ -notmatch 'CompareBackEnds' })
        unimplemented = @($json.diagnostics.unimplemented)
        fps_min = $fps | Select-Object -First 1; fps_median = $fps | Select-Object -Skip ([int][Math]::Floor($fps.Count / 2)) -First 1
    }
    ConvertTo-Json -InputObject @($results) -Depth 4 | Set-Content -LiteralPath $outFile -Encoding utf8
    $r = $results[-1]
    Write-Host ("{0,-12} {1} saída={2} crash={3} erros={4} fps mediana={5} mínimo={6}{7}" -f "$mission$(if ($null -ne $point) { " c$point" })", $r.run, $r.exit, $r.crashed,
        $r.errors.Count, $r.fps_median, $r.fps_min, $(if ($json.frozen) { " IMAGEM PARADA aos $($json.frozen) s (o crash é o dump pedido pelo teste)" } elseif (-not $loaded) { ' A MISSÃO NÃO ABRIU' }))
}
Write-Host $outFile
exit 0
