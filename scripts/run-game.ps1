<#
.SYNOPSIS
  Executa o genrex.exe compilado com pastas fixas de log, saves e cache.

.DESCRIPTION
  Cada execução ganha uma pasta logs/run/<data-hora>/ com o log do runtime
  (app.log_root), a saída do processo e um resumo JSON (duração, código de
  saída, argumentos). Saves e cache ficam em saves/ (gitignored), fora da pasta
  do build, para sobreviverem a rebuilds e trocas de configuração.

.PARAMETER Config    Debug (padrão), Release ou RelWithDebInfo.
.PARAMETER GameRoot  Pasta do jogo ou imagem GDFX (padrão: assets).
.PARAMETER LogLevel  log.level do runtime (padrão info).
.PARAMETER Seconds   Encerra o processo após N segundos (teste de fumaça). 0 = sem limite.
.PARAMETER Extra     Outras configurações, ex.: '--gpu.vsync=false','--log.categories.gpu=debug'.
.PARAMETER InputScript  Roteiro de entrada (docs/TESTING.md): usa só o controle virtual "script"
                        (--hid.drivers=script, --hid.background_input=true); controles físicos e
                        teclado ficam de fora, para o teste ser reprodutível.
.PARAMETER Live      Controle virtual ao vivo: comandos com scripts/pad.ps1 durante a execução
                     (arquivo logs/live-input.txt, zerado no início). Combina com -InputScript.
.PARAMETER Saves     Pasta de saves/perfil (padrão saves/user). Testes usam uma pasta própria.

  Saída: o código de saída do jogo; 124 se encerrado por -Seconds.
#>
[CmdletBinding()]
param(
    [ValidateSet('Debug', 'Release', 'RelWithDebInfo')] [string] $Config = 'Debug',
    [string] $GameRoot,
    [string] $LogLevel = 'info',
    [int] $Seconds = 0,
    [string[]] $Extra = @(),
    [string] $InputScript,
    [switch] $Live,
    [string] $Saves
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\lib\common.ps1"
$Root = Get-GenRexRoot
$exe = Join-Path $Root "out\build\win-amd64\$Config\genrex.exe"
if (-not (Test-Path -LiteralPath $exe)) { throw "$exe não existe — rode scripts/build-game.ps1 -Config $Config." }
if (-not $GameRoot) { $GameRoot = Join-Path $Root 'assets' }
$GameRoot = (Resolve-Path -LiteralPath $GameRoot).Path

$stamp = Get-GenRexStamp
$runDir = Join-Path (Get-GenRexLogDir 'run') "$stamp-$Config"
New-Item -ItemType Directory -Force -Path $runDir | Out-Null
$user = if ($Saves) { $Saves } else { Join-Path $Root 'saves\user' }
$cache = Join-Path $Root 'saves\cache'
New-Item -ItemType Directory -Force -Path $user, $cache | Out-Null

$gameArgs = @(
    "--title.game_root=$GameRoot",
    "--app.log_root=$runDir",
    "--app.user_root=$user",
    "--app.cache_root=$cache",
    "--log.level=$LogLevel"
) + $Extra
if ($InputScript) {
    $InputScript = (Resolve-Path -LiteralPath $InputScript).Path
    $env:GENREX_INPUT_SCRIPT = $InputScript
    Copy-Item -LiteralPath $InputScript -Destination (Join-Path $runDir 'input-script.txt')
    Write-Host "roteiro: $InputScript"
}
if ($Live) {
    $liveFile = Join-Path $Root 'logs\live-input.txt'
    Set-Content -LiteralPath $liveFile -Value $null -NoNewline
    $env:GENREX_INPUT_LIVE = $liveFile
    Write-Host "ao vivo: $liveFile (comandos: scripts/pad.ps1)"
}
if ($InputScript -or $Live) {
    $gameArgs += @('--hid.drivers=script', '--hid.background_input=true')
}

Write-Host "exe : $exe"
Write-Host "run : $runDir"
Write-Host "args: $($gameArgs -join ' ')"
$t0 = Get-Date
# Argumentos com espaço precisam de aspas na linha de comando do processo.
$argLine = ($gameArgs | ForEach-Object { if ($_ -match '\s') { '"' + $_ + '"' } else { $_ } }) -join ' '
$p = Start-Process -FilePath $exe -ArgumentList $argLine -WorkingDirectory $Root -PassThru `
    -RedirectStandardOutput (Join-Path $runDir 'stdout.txt') -RedirectStandardError (Join-Path $runDir 'stderr.txt')
$timedOut = $false
if ($Seconds -gt 0) {
    if (-not $p.WaitForExit($Seconds * 1000)) {
        $timedOut = $true
        Write-Host "limite de $Seconds s: encerrando o processo $($p.Id)"
        Stop-Process -Id $p.Id -Force
        $p.WaitForExit()
    }
} else {
    $p.WaitForExit()
}
$code = if ($timedOut) { 124 } else { $p.ExitCode }
$secs = [Math]::Round(((Get-Date) - $t0).TotalSeconds, 1)

$logs = Get-ChildItem -LiteralPath $runDir -File -Filter *.log -ErrorAction SilentlyContinue
$summary = [ordered]@{
    started = $t0.ToString('s'); seconds = $secs; exit_code = $code; timed_out = $timedOut
    config = $Config; exe = $exe; args = $gameArgs; logs = @($logs.Name)
}
$summary | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $runDir 'run.json') -Encoding utf8

Write-Host "`nsaída $code em $secs s$(if ($timedOut) { ' (encerrado pelo limite)' })"
foreach ($l in $logs) {
    Write-Host "--- $($l.Name) (últimas linhas)"
    Get-Content -LiteralPath $l.FullName -Tail 15
}
$errCount = ($logs | ForEach-Object { Select-String -LiteralPath $_.FullName -Pattern ' [EC] ' } | Measure-Object).Count
Write-Host "linhas de erro/crítico no log: $errCount"
exit $code
