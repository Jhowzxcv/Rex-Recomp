<#
.SYNOPSIS
  Compila e instala o ReXGlue SDK (third_party/rexglue-sdk, v0.14.0) com o
  procedimento oficial do SDK (docs/site/pages/getting-started.md):
    cmake --preset win-amd64
    cmake --build out/build/win-amd64 --config <cfg> --target install

.DESCRIPTION
  - Abre o ambiente x64 do VS 2026 (Launch-VsDevShell.ps1 -Arch amd64).
  - Põe na frente do PATH o Clang do VS (>= 22) e o CMake/Ninja fixados em tools/.
  - Aplica as correções de patches/rexglue-sdk (lib/sdk-patches.ps1).
  - Compila uma configuração por vez (padrão: Release, Debug, RelWithDebInfo),
    com log por configuração em logs/build/.
  Instala em third_party/rexglue-sdk/out/install/win-amd64.

.PARAMETER Config  Configurações a compilar, na ordem.
.PARAMETER Jobs    Paralelismo do Ninja (padrão: núcleos lógicos).
.PARAMETER Target  Alvo do build (padrão: install). Testes do SDK: rextest_check_all.
#>
[CmdletBinding()]
param(
    [string[]] $Config = @('Release', 'Debug', 'RelWithDebInfo'),
    [int] $Jobs = [Environment]::ProcessorCount,
    [string] $Target = 'install'
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\lib\common.ps1"
. "$PSScriptRoot\lib\sdk-patches.ps1"
# Via "pwsh -File", "-Config Debug,Release" chega como um texto só.
$Config = @($Config -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
$Root  = Get-GenRexRoot
$Sdk   = Join-Path $Root 'third_party\rexglue-sdk'
$LogDir = Get-GenRexLogDir 'build'

Sync-GenRexSdkPatches -Sdk $Sdk
Enter-GenRexDevShell -Jobs $Jobs | Format-List | Out-String | Write-Host

Set-Location $Sdk
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$cfgLog = Join-Path $LogDir "sdk-configure-$stamp.log"
cmake --preset win-amd64 *>&1 | Tee-Object -FilePath $cfgLog | Select-Object -Last 5
if ($LASTEXITCODE -ne 0) { throw "configure falhou ($LASTEXITCODE) — ver $cfgLog" }

foreach ($c in $Config) {
    $log = Join-Path $LogDir "sdk-$Target-$c-$stamp.log"
    $t0 = Get-Date
    Write-Host "`n== $c ($($t0.ToString('HH:mm:ss'))) -> $log"
    cmake --build out/build/win-amd64 --config $c --target $Target *>&1 | Out-File -FilePath $log -Encoding utf8
    $code = $LASTEXITCODE
    $mins = [Math]::Round(((Get-Date) - $t0).TotalMinutes, 1)
    Get-Content $log -Tail 4
    if ($code -ne 0) { throw "$Target $c falhou ($code) em $mins min — ver $log" }
    $free = [Math]::Round((Get-PSDrive C).Free / 1GB, 1)
    Write-Host "[ok] $c em $mins min; livre em C: $free GB"
}

$rex = Join-Path $Sdk 'out\install\win-amd64\bin\rexglue.exe'
if (Test-Path $rex) {
    # O SDK só serve se o rexglue.exe compilado rodar: confere aqui, com erro claro.
    $global:LASTEXITCODE = 0
    $output = @(& $rex --version 2>&1)   # inteira: cortar o pipeline perde o código de saída
    $code = $LASTEXITCODE
    $version = $output | Select-Object -First 1
    if ($code -eq -1058471934) {
        throw ('O Windows bloqueou o rexglue.exe recém-compilado (0xC0E90002, STATUS_SYSTEM_INTEGRITY_POLICY_VIOLATION): ' +
               'o Controle Inteligente de Aplicativos recusa programas sem assinatura conhecida. ' +
               'Ver docs/INSTALL.md, "Problemas comuns".')
    }
    if ($code -ne 0) { throw "O rexglue.exe compilado não rodou (código $code) — ver docs/INSTALL.md, ""Problemas comuns""." }
    Write-Host "`nrexglue: $version"
}
