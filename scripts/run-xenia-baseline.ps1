<#
.SYNOPSIS
  Roda o jogo no Xenia Canary instalado (só referência, D-009) e guarda o log da sessão.

.DESCRIPTION
  - Usa o Xenia Canary de -Xenia ou da variável GENREX_XENIA com opções de linha de comando,
    sem editar a configuração do usuário. Saves e cache desta sessão vão para
    saves/xenia/ (gitignored), separados do conteúdo de outros jogos.
  - Faz cópia do xenia-canary.config.toml antes; se o Xenia regravar o arquivo
    durante a sessão, a versão original é restaurada e a alterada fica no log.
  - Resume o log: contagem por nível (i> w> !> d>), mensagens de "não
    implementado"/stub e as linhas de erro únicas — insumo para a Fase 4
    (exports do kernel/XAM que o jogo usa e que o runtime precisa ter).

.PARAMETER Target   default.xex ou imagem (padrão: assets\default.xex).
.PARAMETER Seconds  Encerra após N segundos (teste de boot). 0 = até fechar a janela.
.PARAMETER LogLevel 0=erro 1=aviso 2=info 3=debug (padrão 2).
.PARAMETER Extra    Outras opções do Xenia, ex.: '--gpu=vulkan'.
.PARAMETER Xenia    Caminho do executável.
#>
[CmdletBinding()]
param(
    [string] $Target,
    [int] $Seconds = 0,
    [ValidateRange(0, 3)] [int] $LogLevel = 2,
    [string[]] $Extra = @(),
    [string] $Xenia = $env:GENREX_XENIA
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\lib\common.ps1"
$Root = Get-GenRexRoot
if (-not $Target) { $Target = Join-Path $Root 'assets\default.xex' }
$Target = (Resolve-Path -LiteralPath $Target).Path
if (-not $Xenia) { throw 'Informe o Xenia Canary com -Xenia ou com a variável GENREX_XENIA.' }
if (-not (Test-Path -LiteralPath $Xenia)) { throw "Xenia não encontrado em $Xenia" }

$stamp = Get-GenRexStamp
$runDir = Join-Path (Get-GenRexLogDir 'xenia') $stamp
New-Item -ItemType Directory -Force -Path $runDir | Out-Null
$content = Join-Path $Root 'saves\xenia\content'
$cache = Join-Path $Root 'saves\xenia\cache'
New-Item -ItemType Directory -Force -Path $content, $cache | Out-Null
$log = Join-Path $runDir 'xenia.log'

$cfg = Join-Path (Split-Path -Parent $Xenia) 'xenia-canary.config.toml'
$cfgBackup = Join-Path $runDir 'config.before.toml'
if (Test-Path -LiteralPath $cfg) { Copy-Item -LiteralPath $cfg -Destination $cfgBackup }

$xArgs = @(
    "--log_file=$log", "--log_level=$LogLevel", '--flush_log=true', '--log_to_stdout=false',
    "--content_root=$content", "--cache_root=$cache", '--discord=false'
) + $Extra + @($Target)
$argLine = Join-WinArguments $xArgs

Write-Host "xenia : $Xenia"
Write-Host "alvo  : $Target"
Write-Host "sessão: $runDir"
$t0 = Get-Date
$p = Start-Process -FilePath $Xenia -ArgumentList $argLine -WorkingDirectory (Split-Path -Parent $Xenia) -PassThru
$timedOut = $false
if ($Seconds -gt 0) {
    if (-not $p.WaitForExit($Seconds * 1000)) {
        $timedOut = $true
        Write-Host "limite de $Seconds s: encerrando o Xenia ($($p.Id))"
        Stop-Process -Id $p.Id -Force
        $p.WaitForExit()
    }
} else {
    Write-Host 'Feche a janela do Xenia para terminar a sessão.'
    $p.WaitForExit()
}
$secs = [Math]::Round(((Get-Date) - $t0).TotalSeconds, 1)

# Config do usuário intacta?
$cfgChanged = $false
if ((Test-Path -LiteralPath $cfgBackup) -and (Get-FileHash $cfg).Hash -ne (Get-FileHash $cfgBackup).Hash) {
    $cfgChanged = $true
    Copy-Item -LiteralPath $cfg -Destination (Join-Path $runDir 'config.after.toml')
    Copy-Item -LiteralPath $cfgBackup -Destination $cfg -Force
    Write-Host 'O Xenia regravou a configuração; restaurei a original (cópia da alterada no log da sessão).'
}

# Resumo do log
$summary = [ordered]@{
    started = $t0.ToString('s'); seconds = $secs; timed_out = $timedOut
    exit_code = if ($timedOut) { $null } else { $p.ExitCode }
    target = $Target; args = $xArgs; config_restored = $cfgChanged
}
if (Test-Path -LiteralPath $log) {
    $lines = Get-Content -LiteralPath $log -Encoding utf8
    $levels = [ordered]@{}
    foreach ($g in ($lines | ForEach-Object { if ($_ -match '^([iwd!])>') { $Matches[1] } } | Group-Object)) { $levels[$g.Name] = $g.Count }
    $norm = { param($l) ($l -replace '^[iwd!]> [0-9A-F]{8} ', '') -replace '0x[0-9A-Fa-f]{4,}', '0x…' -replace '\b[0-9A-F]{8}\b', '…' }
    # Só linhas de log (prefixo de nível); o início do arquivo é o despejo da configuração.
    $unimpl = $lines | Where-Object { $_ -match '^[iwd!]> ' -and $_ -match '(?i)unimplemented|not implemented|stub' } | ForEach-Object { & $norm $_ } |
        Group-Object | Sort-Object Count -Descending | Select-Object Count, Name
    $errors = $lines | Where-Object { $_ -match '^!>' } | ForEach-Object { & $norm $_ } |
        Group-Object | Sort-Object Count -Descending | Select-Object Count, Name
    # Tabela de importações do módulo: "   F 82000614 831782CC 04D (  77) !! Nome"
    # — "!!" marca export que o Xenia não implementa (insumo da Fase 4).
    $missing = @($lines | ForEach-Object { if ($_ -match '^\s+[FV] [0-9A-F]{8} [0-9A-F]{8} [0-9A-F]{3} \(\s*\d+\) !! (\S+)') { $Matches[1] } } | Sort-Object -Unique)
    $summary.lines = $lines.Count
    $summary.levels = $levels
    $summary.imports_unimplemented_in_xenia = $missing
    $summary.unimplemented = @($unimpl | Select-Object -First 200 | ForEach-Object { "$($_.Count)x $($_.Name)" })
    $summary.errors = @($errors | Select-Object -First 200 | ForEach-Object { "$($_.Count)x $($_.Name)" })
    $booted = [bool]($lines | Where-Object { $_ -match 'Setup: Initializing Memory' } | Select-Object -First 1)
    $summary.emulator_started = $booted
    Write-Host "`nlog: $($lines.Count) linhas; níveis: $(($levels.GetEnumerator() | ForEach-Object { "$($_.Key)>=$($_.Value)" }) -join ' ')"
    if (-not $booted) { Write-Host 'O emulador não iniciou (log parou antes de "Setup: Initializing Memory"; já ocorreu com a sessão do Windows bloqueada).' -ForegroundColor Yellow }
    Write-Host "importações não implementadas no Xenia: $($missing.Count)"
    Write-Host "não implementado/stub (únicos): $(@($unimpl).Count); erros únicos: $(@($errors).Count)"
    $unimpl | Select-Object -First 15 | ForEach-Object { "  $($_.Count)x $($_.Name)" }
} else {
    Write-Host 'O Xenia não gravou log.' -ForegroundColor Yellow
}
$summary | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $runDir 'session.json') -Encoding utf8
Write-Host "resumo: $(Join-Path $runDir 'session.json')"
