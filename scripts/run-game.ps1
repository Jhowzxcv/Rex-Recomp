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
.PARAMETER Hidden    Teste de fundo: janela numa área de trabalho separada do Windows (não aparece,
                     não ganha foco), sem som, prioridade abaixo do normal e só controle virtual.
.PARAMETER Adapter   Placa do Direct3D 12 (gpu.d3d12.adapter): -1 a primeira, 0..15 pelo índice.
.PARAMETER Affinity  Máscara de núcleos do processo (0 = todos), ex.: 0xF0.
.PARAMETER Exe       Executável a rodar no lugar do build de -Config (comparar builds; bench.ps1).
.PARAMETER CaptureAt Segundos (desde o início) em que a janela é capturada em <pasta>/cap-NNN.png (-Hidden).

.PARAMETER DumpFrozen  Com -Hidden e -CaptureAt: se duas capturas seguidas saem idênticas, a imagem parou;
                     pede o dump de teste (D-017), que encerra o jogo, e anota "frozen" no run.json.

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
    [switch] $RealPads,
    [switch] $Hidden,
    [int] $Adapter = -1,
    [uint64] $Affinity = 0,
    [int[]] $CaptureAt = @(),
    [switch] $DumpFrozen,
    [string] $Exe
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\lib\common.ps1"
$Root = Get-GenRexRoot
$exe = if ($Exe) { (Resolve-Path -LiteralPath $Exe).Path } else { Join-Path $Root "out\build\win-amd64\$Config\genrex.exe" }
if (-not (Test-Path -LiteralPath $exe)) { throw "$exe não existe — rode scripts/build-game.ps1 -Config $Config." }
if (-not $GameRoot) { $GameRoot = Join-Path $Root 'assets' }
$GameRoot = (Resolve-Path -LiteralPath $GameRoot).Path

$stamp = Get-GenRexStamp
$runDir = Join-Path (Get-GenRexLogDir 'run') "$stamp-$Config"
# Duas execuções no mesmo segundo não podem dividir a pasta: sem -Force, criar falha se ela existe.
while (-not (New-Item -ItemType Directory -Path $runDir -ErrorAction SilentlyContinue)) {
    if (-not (Test-Path -LiteralPath $runDir)) { throw "não foi possível criar $runDir" }
    Start-Sleep -Milliseconds 1100
    $runDir = Join-Path (Get-GenRexLogDir 'run') "$(Get-Date -Format 'yyyyMMdd-HHmmss')-$Config"
}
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
if ($DumpFrozen -and -not $Live) {
    $liveFile = Join-Path $runDir 'ao-vivo.txt'
    $previousLive = $env:GENREX_INPUT_LIVE
    Set-Content -LiteralPath $liveFile -Value $null -NoNewline
    $env:GENREX_INPUT_LIVE = $liveFile
}
if ($InputScript -or $Live -or $Hidden) {
    $gameArgs += @('--hid.drivers=script', '--hid.background_input=true')
}
if ($Hidden) { $gameArgs += '--apu.mute=true' }
if ($Adapter -ge 0) { $gameArgs += "--gpu.d3d12.adapter=$Adapter" }

Write-Host "exe : $exe"
Write-Host "run : $runDir"
Write-Host "args: $($gameArgs -join ' ')"
$t0 = Get-Date
# Argumentos com espaço precisam de aspas na linha de comando do processo.
$argLine = Join-WinArguments $gameArgs
if ($Hidden) {
    . "$PSScriptRoot\lib\hidden-desktop.ps1"
    # 0x4000 = BELOW_NORMAL_PRIORITY_CLASS: o que a pessoa estiver usando vem primeiro.
    $p = Get-Process -Id ([GenRex.HiddenDesktop]::Start($exe, $argLine, $Root, 0x4000, $Affinity))
    $null = $p.Handle   # mantém o código de saída legível depois do fim
} else {
    $p = Start-Process -FilePath $exe -ArgumentList $argLine -WorkingDirectory $Root -PassThru `
        -RedirectStandardOutput (Join-Path $runDir 'stdout.txt') -RedirectStandardError (Join-Path $runDir 'stderr.txt')
}
if ($DumpFrozen -and -not $Live) { $env:GENREX_INPUT_LIVE = $previousLive }   # não vaza para a próxima execução
$timedOut = $false
$frozen = $null
$lastHash = $null
$captures = [Collections.Generic.Queue[int]]::new([int[]]@($CaptureAt | Sort-Object))
while (-not $p.WaitForExit(250)) {
    $elapsed = ((Get-Date) - $t0).TotalSeconds
    if ($Hidden -and $captures.Count -and $elapsed -ge $captures.Peek()) {
        $at = $captures.Dequeue()
        $file = Join-Path $runDir ('cap-{0:D3}.png' -f $at)
        Write-Host "captura ${at}s: $([GenRex.HiddenDesktop]::Capture($p.Id, $file))"
        $hash = if (Test-Path -LiteralPath $file) { (Get-FileHash -LiteralPath $file).Hash }
        if ($DumpFrozen -and $hash -and $hash -eq $lastHash -and -not $frozen) {
            $frozen = $at
            Write-Host "imagem parada desde a captura anterior a ${at}s: pedindo o dump"
            Add-Content -LiteralPath $liveFile -Value 'crash'
        }
        $lastHash = $hash
    }
    if ($Seconds -gt 0 -and $elapsed -ge $Seconds) {
        $timedOut = $true
        Write-Host "limite de $Seconds s: encerrando o processo $($p.Id)"
        Stop-Process -Id $p.Id -Force
        $p.WaitForExit()
        break
    }
}
$code = if ($timedOut) { 124 } else { $p.ExitCode }
$secs = [Math]::Round(((Get-Date) - $t0).TotalSeconds, 1)

$logs = Get-ChildItem -LiteralPath $runDir -File -Filter *.log -ErrorAction SilentlyContinue
$summary = [ordered]@{
    started = $t0.ToString('s'); seconds = $secs; exit_code = $code; timed_out = $timedOut; frozen = $frozen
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
# Um crash de verdade também deixa a janela parada, mas aí o jogo não atende o pedido de dump.
if (-not ($text -match 'crash de teste pedido')) { $summary.frozen = $null }
$summary | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $runDir 'run.json') -Encoding utf8
if ($crash.Count) { Write-Host "[CRASH] $($crash[0..([Math]::Min(2,$crash.Count-1))] -join ' | ')" -ForegroundColor Red }
if ($unimpl.Count) { Write-Host "chamadas não implementadas usadas: $($unimpl -join ', ')" }
exit $code
