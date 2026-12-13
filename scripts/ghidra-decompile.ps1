# Generator Rex Recompiled — autor: Jhowzxcv (https://github.com/Jhowzxcv)
<#
.SYNOPSIS
  Descompila (Ghidra headless) as funções que referenciam strings ou endereços.

.DESCRIPTION
  Reabre o projeto já analisado por ghidra-analyze.ps1 (out\ghidra), sem reanalisar
  e sem gravar (-readOnly), e roda scripts/ghidra/DecompileRefs.java. A saída vai
  para logs/ghidra/decompile-<data>.txt (gitignored: é código derivado do jogo).

.PARAMETER Targets  Endereços (0x8211...) ou textos exatos de strings.
.EXAMPLE
  pwsh scripts/ghidra-decompile.ps1 'GAME:\Revision.ini' 'game:\autoexec_commands.txt'
#>
[CmdletBinding(PositionalBinding = $false)]
param(
    [Parameter(Mandatory, Position = 0, ValueFromRemainingArguments)] [string[]] $Targets,
    [ValidatePattern('^\d+[MG]$')] [string] $MaxMem = '6G'
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\lib\common.ps1"
$Root = Get-GenRexRoot
$env:JAVA_HOME = Join-Path $Root 'tools\jdk'
$env:PATH = "$env:JAVA_HOME\bin;" + $env:PATH
$env:GHIDRA_HEADLESS_MAXMEM = $MaxMem
$headless = Join-Path $Root 'tools\ghidra\support\analyzeHeadless.bat'
$proj = Join-Path $Root 'out\ghidra'
if (-not (Test-Path (Join-Path $proj 'genrex.gpr'))) { throw 'Projeto do Ghidra ausente — rode scripts/ghidra-analyze.ps1.' }
$out = Join-Path (Get-GenRexLogDir 'ghidra') ("decompile-{0}.txt" -f (Get-GenRexStamp))
$log = "$out.console.txt"
$hArgs = @($proj, 'genrex', '-process', 'default.xex', '-noanalysis', '-readOnly',
    '-scriptPath', (Join-Path $PSScriptRoot 'ghidra'), '-postScript', 'DecompileRefs.java', $out) + $Targets
& $headless @hArgs *> $log
if (-not (Test-Path $out)) { Write-Host "[FALHA] sem saída — ver $log" -ForegroundColor Red; exit 1 }
Write-Host "[ok] $out"
exit 0
