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
.PARAMETER Fullscreen  Tela cheia (padrão do SDK). Sem ela, janela 1280x720 — testes não
                       cobrem o monitor de quem está usando o PC.
.PARAMETER RealPads  Controles físicos e teclado (sdl3 + xinput) mesmo sem -Live/-InputScript.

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
    [string] $Saves,
    [switch] $Fullscreen,
    [switch] $RealPads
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
# Caminho absoluto: o jogo roda com WorkingDirectory = raiz do repo, e um -Saves
# relativo apontaria para outro lugar que a pasta criada aqui.
$user = if ($Saves) { [IO.Path]::GetFullPath($Saves, (Get-Location).Path) } else { Join-Path $Root 'saves\user' }
$cache = Join-Path $Root 'saves\cache'
New-Item -ItemType Directory -Force -Path $user, $cache | Out-Null

$gameArgs = @(
    "--title.game_root=$GameRoot",
    "--app.log_root=$runDir",
    "--app.user_root=$user",
    "--app.cache_root=$cache",
    "--log.level=$LogLevel"
) + $(if ($Fullscreen) { @('--ui.fullscreen=true') } else { @('--ui.fullscreen=false', '--ui.window_width=1280', '--ui.window_height=720') }) `
  + $(if ($RealPads) { @('--hid.drivers=sdl3,xinput') } else { @() }) + $Extra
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
$argLine = Join-WinArguments $gameArgs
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
# Resumo para diagnóstico: crash, chamadas não implementadas e erros únicos.
$text = @($logs | ForEach-Object { Get-Content -LiteralPath $_.FullName })
$crash = @($text | Where-Object { $_ -match 'crash report|exception: ' })
$unimpl = @($text | Where-Object { $_ -match 'unimplemented: ' } | ForEach-Object { ($_ -replace '^.*unimplemented: ', '') -replace '\(.*$', '' } | Sort-Object -Unique)
$errs = @($text | Where-Object { $_ -match '^\S+ \S+ [EC] ' } | ForEach-Object { ($_ -replace '^\S+ \S+ ', '') -replace ' t\d+ ', ' ' -replace '0x[0-9A-Fa-f]+', '#' } | Sort-Object -Unique)
$report = [ordered]@{ crashed = [bool]$crash.Count; crash_lines = $crash | Select-Object -First 6; unimplemented = $unimpl; errors = $errs | Select-Object -First 30 }
$summary.diagnostics = $report
$summary | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $runDir 'run.json') -Encoding utf8
if ($crash.Count) { Write-Host "[CRASH] $($crash[0..([Math]::Min(2,$crash.Count-1))] -join ' | ')" -ForegroundColor Red }
if ($unimpl.Count) { Write-Host "chamadas não implementadas usadas: $($unimpl -join ', ')" }
exit $code
