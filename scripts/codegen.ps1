<#
.SYNOPSIS
  Roda o `rexglue codegen` fora do build, com log, e resume os erros de análise.

.DESCRIPTION
  É o mesmo passo que o build do projeto executa (rexglue_add_codegen), mas
  isolado: mais rápido para iterar na Fase 3. Com -Apply, cada rodada que falhar
  só por alvos de `bl` fora de função acrescenta esses alvos a
  config/functions.toml (scripts/codegen_errors.py) e roda de novo, até:
    - o codegen passar; ou
    - sobrarem só erros que pedem revisão (alvos de `b`, millicode, CallEdge); ou
    - atingir -MaxRounds.
  Nunca usa --force (critério da Fase 3: codegen sem erros de validação).

.PARAMETER Apply      Acrescenta automaticamente os alvos de `bl`.
.PARAMETER GhidraFunctions  functions.csv do Ghidra (scripts/ghidra-analyze.ps1) para
                      localizar alvos de `b`. Padrão: o mais recente em logs/ghidra/.
.PARAMETER ApplyGhidra  Com -Apply, também acrescenta o início (pelo Ghidra) da função
                      que contém cada alvo de `b`. Revisar o resultado no Ghidra.
.PARAMETER MaxRounds  Limite de rodadas com -Apply (padrão 15).
.PARAMETER LogLevel   Nível de log do rexglue (padrão info).
.PARAMETER Threads    Threads do codegen (0 = todas).

  Saída: 0 = codegen ok; 3 = erros de análise restantes; 1 = outra falha.
#>
[CmdletBinding()]
param(
    [switch] $Apply,
    [string] $GhidraFunctions,
    [switch] $ApplyGhidra,
    [int] $MaxRounds = 15,
    [string] $LogLevel = 'info',
    [int] $Threads = 0
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\lib\common.ps1"
$Root = Get-GenRexRoot
Set-Location $Root
$manifest = Join-Path $Root 'genrex_manifest.toml'
if (-not (Test-Path -LiteralPath $manifest)) { throw 'genrex_manifest.toml não existe — rode scripts/init-project.ps1.' }
$LogDir = Get-GenRexLogDir 'codegen'
$rex = Get-RexglueExe
$parser = Join-Path $Root 'scripts\codegen_errors.py'
$funcs = Join-Path $Root 'config\functions.toml'
if (-not $GhidraFunctions) {
    $latest = Get-ChildItem (Join-Path $Root 'logs\ghidra') -Recurse -Filter functions.csv -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime | Select-Object -Last 1
    if ($latest) { $GhidraFunctions = $latest.FullName }
}
if ($GhidraFunctions) { Write-Host "funções do Ghidra: $GhidraFunctions" }
elseif ($ApplyGhidra) { throw '-ApplyGhidra sem functions.csv — rode scripts/ghidra-analyze.ps1.' }

$rounds = if ($Apply) { $MaxRounds } else { 1 }
for ($round = 1; $round -le $rounds; $round++) {
    $stamp = Get-GenRexStamp
    $log = Join-Path $LogDir "codegen-$stamp.log"
    Write-Host "`n== rodada $round ($((Get-Date).ToString('HH:mm:ss'))) -> $log"
    $t0 = Get-Date
    & $rex --log-level $LogLevel --log-file $log codegen $manifest --threads $Threads *>&1 |
        Tee-Object -FilePath "$log.console" | Select-Object -Last 6
    $code = $LASTEXITCODE
    $secs = [Math]::Round(((Get-Date) - $t0).TotalSeconds, 1)
    Write-Host "rexglue codegen: saída $code em $secs s"
    if ($code -eq 0) {
        Write-Host '[ok] codegen sem erros de validação.' -ForegroundColor Green
        Write-Host "generated/: $([Math]::Round(((Get-ChildItem (Join-Path $Root 'generated') -Recurse -File | Measure-Object Length -Sum).Sum)/1MB,1)) MB; livre: $(Get-FreeGB) GB"
        # A validação do codegen não pega goto para rótulo fora da função (tabela de
        # salto com entrada falsa, D-014): checa o código gerado antes do build.
        & py -3.13 -I -X utf8 (Join-Path $PSScriptRoot 'check_generated.py') (Join-Path $Root 'generated\default') --json (Join-Path $LogDir "check-generated-$stamp.json")
        if ($LASTEXITCODE -ne 0) {
            Write-Host '[FALHA] código gerado com goto para rótulo inexistente — declare a tabela em config/switch_tables.toml.' -ForegroundColor Red
            exit 3
        }
        exit 0
    }

    # O relatório pode ter ido para o console e não para o arquivo; junta os dois.
    $merged = Join-Path $LogDir "codegen-$stamp.merged.log"
    Get-Content -LiteralPath $log, "$log.console" -ErrorAction SilentlyContinue | Set-Content -LiteralPath $merged -Encoding utf8
    $json = Join-Path $LogDir "codegen-$stamp.errors.json"
    $pyArgs = @('-3.13', '-I', '-X', 'utf8', $parser, $merged, '--functions', $funcs, '--json', $json)
    if ($Apply) { $pyArgs += '--apply' }
    if ($GhidraFunctions) { $pyArgs += @('--ghidra-functions', $GhidraFunctions) }
    if ($Apply -and $ApplyGhidra) { $pyArgs += '--apply-ghidra' }
    & py @pyArgs
    $pcode = $LASTEXITCODE
    if ($pcode -eq 1) { throw 'codegen_errors.py falhou.' }
    $report = Get-Content -LiteralPath $json -Raw | ConvertFrom-Json
    if (-not $report.errors) {
        Write-Host "codegen falhou sem relatório de análise — ver $log" -ForegroundColor Red
        exit 1
    }
    if (-not $Apply) { exit 3 }
    $newCount = @($report.applied).Count + @($report.applied_ghidra).Count
    if ($newCount -eq 0) {
        Write-Host "`nSem novas funções automáticas; sobram $($report.review.Count) erro(s) para revisão manual." -ForegroundColor Yellow
        exit 3
    }
}
Write-Host "Limite de $MaxRounds rodadas atingido." -ForegroundColor Yellow
exit 3
