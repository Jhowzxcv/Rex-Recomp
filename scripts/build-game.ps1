<#
.SYNOPSIS
  Configura e compila o projeto genrex (procedimento do SDK, getting-started.md):
    cmake --preset win-amd64
    cmake --build --preset win-amd64-<config>

.DESCRIPTION
  O build roda o codegen sozinho (genrex_codegen) e, com REXSDK_DIR (D-002),
  compila o SDK do submódulo junto, já com as correções de patches/rexglue-sdk. Logs em logs/build/game-*.log. Se o build
  parar no codegen, o relatório de análise é resumido por codegen_errors.py.

.PARAMETER Config  Debug (padrão), Release ou RelWithDebInfo. Aceita lista.
.PARAMETER Target  Alvo específico (ex.: genrex_codegen). Padrão: tudo da config.
.PARAMETER Jobs    Paralelismo (padrão: núcleos lógicos).
.PARAMETER Fresh   Reconfigura do zero (cmake --fresh). Não apaga generated/.

  Saída: 0 = ok; 1 = falha (detalhes no log).
#>
[CmdletBinding()]
param(
    [string[]] $Config = @('Debug'),
    [string] $Target,
    [int] $Jobs = [Environment]::ProcessorCount,
    [switch] $Fresh
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\lib\common.ps1"
. "$PSScriptRoot\lib\sdk-patches.ps1"
$Config = @($Config -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
$Root = Get-GenRexRoot
Set-Location $Root
if (-not (Test-Path (Join-Path $Root 'CMakePresets.json'))) { throw 'CMakePresets.json não existe — rode scripts/init-project.ps1.' }
$LogDir = Get-GenRexLogDir 'build'
$stamp = Get-GenRexStamp

Sync-GenRexSdkPatches
$envInfo = Enter-GenRexDevShell -Jobs $Jobs
$envInfo | Format-List | Out-String | Write-Host

$cfgLog = Join-Path $LogDir "game-configure-$stamp.log"
$cfgArgs = @('--preset', 'win-amd64')
if ($Fresh) { $cfgArgs += '--fresh' }
cmake @cfgArgs *>&1 | Tee-Object -FilePath $cfgLog | Select-Object -Last 4
if ($LASTEXITCODE -ne 0) { Write-Host "configure falhou — ver $cfgLog" -ForegroundColor Red; exit 1 }

foreach ($c in $Config) {
    $preset = "win-amd64-$($c.ToLowerInvariant())"
    $log = Join-Path $LogDir "game-$c-$stamp.log"
    $bArgs = @('--build', '--preset', $preset)
    if ($Target) { $bArgs += @('--target', $Target) }
    $t0 = Get-Date
    Write-Host "`n== $preset$(if ($Target) { " ($Target)" }) $($t0.ToString('HH:mm:ss')) -> $log"
    cmake @bArgs *>&1 | Out-File -FilePath $log -Encoding utf8
    $code = $LASTEXITCODE
    $mins = [Math]::Round(((Get-Date) - $t0).TotalMinutes, 1)
    if ($code -ne 0) {
        Write-Host "[FALHA] $c em $mins min (saída $code) — $log" -ForegroundColor Red
        $text = Get-Content -LiteralPath $log -Raw
        if ($text -match '=== ANALYSIS ERRORS ===') {
            Write-Host 'O build parou no codegen. Resumo:'
            py -3.13 -I -X utf8 (Join-Path $Root 'scripts\codegen_errors.py') $log --functions (Join-Path $Root 'config\functions.toml')
            Write-Host 'Para aplicar os alvos de bl e repetir: pwsh scripts/codegen.ps1 -Apply'
        } else {
            Select-String -LiteralPath $log -Pattern '(error|erro)[: ]|FAILED:|undefined symbol|LNK\d{4}' |
                Select-Object -First 25 | ForEach-Object { "  $($_.Line.Trim())" }
        }
        exit 1
    }
    Get-Content -LiteralPath $log -Tail 3
    $warn = (Select-String -LiteralPath $log -Pattern 'warning:' | Measure-Object).Count
    $exe = Join-Path $Root "out\build\win-amd64\$c\genrex.exe"
    $exeInfo = if (Test-Path $exe) { "{0} ({1:N1} MB)" -f $exe, ((Get-Item $exe).Length / 1MB) } else { '(genrex.exe não gerado neste alvo)' }
    Write-Host "[ok] $c em $mins min; avisos: $warn; $exeInfo; livre: $(Get-FreeGB) GB" -ForegroundColor Green
}
exit 0
