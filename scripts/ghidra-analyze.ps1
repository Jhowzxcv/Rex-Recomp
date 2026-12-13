<#
.SYNOPSIS
  Análise headless do default.xex no Ghidra 12.2 + XEXLoaderWV (Fase 2) e
  exportação de funções, seções e strings.

.DESCRIPTION
  - Usa o JDK 25 portátil de tools/jdk (o Ghidra 12.2 exige Java >= 25; o Java
    do sistema não é alterado — JAVA_HOME só neste processo).
  - Instala a extensão XEXLoaderWV em tools/ghidra/Ghidra/Extensions na
    primeira execução (a partir do zip com hash conferido pelo setup).
  - Projeto do Ghidra em out/ghidra/ (gitignored). Exportações em
    logs/ghidra/<data>/ (functions.csv, blocks.csv, strings.tsv) e log do
    headless. Tudo deriva do jogo: nada disso vai para o Git nem para agentes.

.PARAMETER Xex         Arquivo a analisar (padrão: assets\default.xex).
.PARAMETER NoAnalysis  Só importa e exporta (rápido; para testar a cadeia).
.PARAMETER ExportOnly  Reabre o projeto existente e só exporta (sem reimportar).
.PARAMETER MaxCpu      Núcleos para a análise (padrão: todos).
.PARAMETER ProjectDir  Pasta do projeto Ghidra (padrão: out\ghidra; os testes usam uma temporária).
.PARAMETER MaxMem      Heap máximo da JVM (padrão 8G). O padrão do Ghidra (2G) estoura na análise
                       do XEX do jogo (OutOfMemoryError no AddressTableAnalyzer, 13/12).
#>
[CmdletBinding()]
param(
    [string] $Xex,
    [switch] $NoAnalysis,
    [switch] $ExportOnly,
    [int] $MaxCpu = [Environment]::ProcessorCount,
    [string] $ProjectDir,
    [ValidatePattern('^\d+[MG]$')] [string] $MaxMem = '8G'
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\lib\common.ps1"
$Root = Get-GenRexRoot
$Tools = Join-Path $Root 'tools'
if (-not $Xex) { $Xex = Join-Path $Root 'assets\default.xex' }
$Xex = (Resolve-Path -LiteralPath $Xex).Path

$jdk = Join-Path $Tools 'jdk'
if (-not (Test-Path (Join-Path $jdk 'bin\java.exe'))) { throw 'JDK 25 ausente — rode scripts/setup-toolchain.ps1 -Only jdk.' }
$env:JAVA_HOME = $jdk
$env:GHIDRA_HEADLESS_MAXMEM = $MaxMem
$env:PATH = "$jdk\bin;" + $env:PATH

$ghidra = Join-Path $Tools 'ghidra'
$headless = Join-Path $ghidra 'support\analyzeHeadless.bat'
if (-not (Test-Path $headless)) { throw 'Ghidra ausente — rode scripts/setup-toolchain.ps1 -Only ghidra.' }
$extDir = Join-Path $ghidra 'Ghidra\Extensions\XEXLoaderWV'
if (-not (Test-Path (Join-Path $extDir 'lib\XEXLoaderWV.jar'))) {
    $zip = Get-ChildItem (Join-Path $Tools 'ghidra-extensions') -Filter '*XEXLoaderWV.zip' | Select-Object -First 1
    if (-not $zip) { throw 'Zip da XEXLoaderWV ausente — rode scripts/setup-toolchain.ps1 -Only xexloader.' }
    & (Join-Path $Tools '7zip\7z.exe') x $zip.FullName "-o$(Join-Path $ghidra 'Ghidra\Extensions')" -y | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "falha ao extrair $($zip.Name)" }
    Write-Host "[ok] XEXLoaderWV instalada em $extDir"
}

$projDir = if ($ProjectDir) { $ProjectDir } else { Join-Path $Root 'out\ghidra' }
New-Item -ItemType Directory -Force -Path $projDir | Out-Null
$outDir = Join-Path (Get-GenRexLogDir 'ghidra') (Get-GenRexStamp)
New-Item -ItemType Directory -Force -Path $outDir | Out-Null
$scriptPath = Join-Path $Root 'scripts\ghidra'
$progName = [IO.Path]::GetFileName($Xex)

$hArgs = @($projDir, 'genrex')
if ($ExportOnly) {
    $hArgs += @('-process', $progName, '-noanalysis')
} else {
    $hArgs += @('-import', $Xex, '-overwrite')
    if ($NoAnalysis) { $hArgs += '-noanalysis' }
}
$hArgs += @(
    '-scriptPath', $scriptPath,
    '-postScript', 'ExportProgramInfo.java', $outDir,
    '-log', (Join-Path $outDir 'headless.log'),
    '-scriptlog', (Join-Path $outDir 'script.log'),
    '-max-cpu', "$MaxCpu"
)

Write-Host "java  : $((& "$jdk\bin\java.exe" -version 2>&1 | Select-Object -First 1))"
Write-Host "xex   : $Xex"
Write-Host "saída : $outDir"
$t0 = Get-Date
& $headless @hArgs *>&1 | Out-File -FilePath (Join-Path $outDir 'console.txt') -Encoding utf8
$code = $LASTEXITCODE
$mins = [Math]::Round(((Get-Date) - $t0).TotalMinutes, 1)
Get-Content (Join-Path $outDir 'console.txt') | Select-String -Pattern 'GENREX export|ERROR|Exception|Import succeeded|IMPORTING|Loader|REPORT' |
    Select-Object -First 20 | ForEach-Object { "  $($_.Line.Trim())" }
if ($code -ne 0 -or -not (Test-Path (Join-Path $outDir 'functions.csv'))) {
    Write-Host "[FALHA] headless saiu com $code em $mins min — ver $outDir\console.txt" -ForegroundColor Red
    exit 1
}
$nf = (Get-Content (Join-Path $outDir 'functions.csv')).Count - 1
$ns = (Get-Content (Join-Path $outDir 'strings.tsv')).Count - 1
Write-Host "[ok] $nf funções, $ns strings em $mins min -> $outDir" -ForegroundColor Green
