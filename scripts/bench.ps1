# Rex-Recomp — autor: Jhowzxcv (https://github.com/Jhowzxcv)
<#
.SYNOPSIS
  Compara o desempenho de variações de configuração (ou de executáveis) em segundo plano.

.DESCRIPTION
  Roda cada variação com o mesmo roteiro, invisível (run-game.ps1 -Hidden), em
  rodadas intercaladas (A B C, A B C, ...) para o ruído do PC cair igual sobre
  todas, e resume o FPS e os tempos de quadro de uma janela de tempo do roteiro.
  Saída: tabela e logs/bench/<data-hora>.json.

.PARAMETER Variants  Tabela nome -> opções do jogo, ex.:
                     [ordered]@{ base = @(); 'sem vsync' = @('--gpu.vsync=false') }.
.PARAMETER Repeat    Rodadas de cada variação (padrão 2).
.PARAMETER Adapter   Placa do Direct3D 12 (gpu.d3d12.adapter).
.PARAMETER From / To Janela medida, em segundos desde o início (padrão 65 a 95: queda livre).
.PARAMETER Saves     Modelo do save (padrão saves/test-apc): cada rodada usa uma cópia.
.PARAMETER Exe       Tabela nome -> executável, para comparar builds (padrão: Release atual).
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [Collections.IDictionary] $Variants,
    [int] $Repeat = 2,
    [int] $Adapter = -1,
    [int] $From = 65,
    [int] $To = 95,
    [string] $InputScript = 'tests\input\perf_skydive.txt',
    [string] $Saves = 'saves\test-apc',
    [uint64] $Affinity = 0,
    [Collections.IDictionary] $Exe = @{},
    [int[]] $CaptureAt = @()
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\lib\common.ps1"
$Root = Get-GenRexRoot
$outDir = Get-GenRexLogDir 'bench'
$stamp = Get-GenRexStamp
$template = [IO.Path]::GetFullPath($Saves, $Root)
$work = Join-Path $Root 'saves\bench'
$script = [IO.Path]::GetFullPath($InputScript, $Root)
$inv = [Globalization.CultureInfo]::InvariantCulture
$rows = [Collections.Generic.List[object]]::new()
for ($r = 1; $r -le $Repeat; $r++) {
    foreach ($name in $Variants.Keys) {
        # Mesmo save em toda rodada: o jogo grava progresso e mudaria o ponto de partida.
        if (Test-Path $work) { Remove-Item $work -Recurse -Force }
        Copy-Item $template $work -Recurse
        $before = Get-Date
        $extra = @('--genrex.log_fps=1', '--gpu.xenos.store_shaders=true') + @($Variants[$name])
        $runArgs = @{ Config = 'Release'; Hidden = $true; Adapter = $Adapter; Affinity = $Affinity; Seconds = $To + 2
                      InputScript = $script; Saves = $work; Extra = $extra; CaptureAt = $CaptureAt }
        if ($Exe.Contains($name)) { $runArgs.Exe = $Exe[$name] }
        & "$PSScriptRoot\run-game.ps1" @runArgs *> (Join-Path $outDir 'ultima-rodada.txt')
        $dir = Get-ChildItem (Join-Path $Root 'logs\run') -Directory | Where-Object CreationTime -ge $before.AddSeconds(-1) |
            Sort-Object CreationTime -Descending | Select-Object -First 1
        $log = Join-Path $dir.FullName 'genrex_001.log'
        $lines = @(Get-Content -LiteralPath $log)
        $t0 = [datetime]::ParseExact($lines[0].Substring(0, 23), 'yyyy-MM-dd HH:mm:ss.fff', $inv)
        $frames = 0; $secs = 0.0; $p50 = @(); $p95 = @(); $worst = 0.0
        foreach ($l in $lines) {
            if ($l -notmatch ' fps: ([\d.]+) quadros=(\d+) p50=([\d.]+)ms p95=([\d.]+)ms p99=([\d.]+)ms max=([\d.]+)ms') { continue }
            $m = $Matches
            $t = ([datetime]::ParseExact($l.Substring(0, 23), 'yyyy-MM-dd HH:mm:ss.fff', $inv) - $t0).TotalSeconds
            if ($t -lt $From -or $t -gt $To) { continue }
            $n = [int]$m[2]; $frames += $n; $secs += $n / [double]::Parse($m[1], $inv)
            $p50 += [double]::Parse($m[3], $inv); $p95 += [double]::Parse($m[4], $inv)
            $worst = [Math]::Max($worst, [double]::Parse($m[6], $inv))
        }
        $crash = [bool]($lines -match 'crash report')
        $row = [pscustomobject]@{
            variante = $name; rodada = $r
            fps = if ($secs) { [Math]::Round($frames / $secs, 1) } else { 0 }
            p50ms = [Math]::Round(($p50 | Measure-Object -Average).Average, 2)
            p95ms = [Math]::Round(($p95 | Measure-Object -Average).Average, 2)
            piorms = [Math]::Round($worst, 1); crash = $crash; pasta = $dir.Name
        }
        $rows.Add($row)
        Write-Host ('{0,-28} r{1}  {2,6} FPS  p50 {3,6} ms  p95 {4,6} ms{5}' -f $name, $r, $row.fps, $row.p50ms, $row.p95ms, $(if ($crash) { '  [CRASH]' }))
    }
}
if (Test-Path $work) { Remove-Item $work -Recurse -Force }
$first = @($Variants.Keys)[0]
$base = ($rows | Where-Object variante -eq $first | Measure-Object fps -Average).Average
Write-Host ''
$summary = foreach ($name in $Variants.Keys) {
    $s = $rows | Where-Object variante -eq $name
    $avg = ($s | Measure-Object fps -Average).Average
    [pscustomobject]@{
        variante = $name; fps = [Math]::Round($avg, 1); ganho = '{0:+0.0;-0.0;0.0}%' -f (100 * ($avg / $base - 1))
        min = ($s | Measure-Object fps -Minimum).Minimum; max = ($s | Measure-Object fps -Maximum).Maximum
        p50ms = [Math]::Round(($s | Measure-Object p50ms -Average).Average, 2)
        p95ms = [Math]::Round(($s | Measure-Object p95ms -Average).Average, 2); crashes = @($s | Where-Object crash).Count
    }
}
$summary | Format-Table -AutoSize | Out-String -Width 160 | Write-Host
[ordered]@{ quando = $stamp; adapter = $Adapter; janela = @($From, $To); variantes = $Variants; rodadas = $rows; resumo = $summary } |
    ConvertTo-Json -Depth 6 | Set-Content (Join-Path $outDir "$stamp.json") -Encoding utf8
Write-Host "resultado: logs/bench/$stamp.json"