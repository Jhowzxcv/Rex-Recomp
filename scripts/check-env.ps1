<#
.SYNOPSIS
  Verifica o ambiente de build do Rex-Recomp e imprime um relatório.
  Só lê; não instala nada. Código de saída 0 = pronto para compilar o SDK.
#>
$ErrorActionPreference = 'Continue'
$Root  = Split-Path -Parent $PSScriptRoot
$Tools = Join-Path $Root 'tools'
$fail = 0

function Report([string]$name, [bool]$ok, [string]$detail, [bool]$required = $true) {
    $tag = if ($ok) { '[ok]  ' } elseif ($required) { '[FAIL]' } else { '[warn]' }
    Write-Host ("{0} {1,-26} {2}" -f $tag, $name, $detail)
    if (-not $ok -and $required) { $script:fail++ }
}

function Try-Version([string]$exe, [string[]]$a) {
    try { return (& $exe @a 2>&1 | Select-Object -First 1) -as [string] } catch { return $null }
}

# Ferramentas portáteis do projeto
$cmake = Join-Path $Tools 'cmake\bin\cmake.exe'
$ninja = Join-Path $Tools 'ninja\ninja.exe'
Report 'CMake (tools/)' (Test-Path $cmake) (Try-Version $cmake '--version')
Report 'Ninja (tools/)' (Test-Path $ninja) (Try-Version $ninja '--version')
Report 'Ghidra (tools/)' (Test-Path (Join-Path $Tools 'ghidra\ghidraRun.bat')) 'tools/ghidra' $false
Report 'Git' ([bool](Get-Command git -ErrorAction SilentlyContinue)) (Try-Version 'git' '--version')
Report 'Java (Ghidra)' ([bool](Get-Command java -ErrorAction SilentlyContinue)) ((java -version 2>&1 | Select-Object -First 1) -as [string]) $false
Report 'Python (py -3.13)' ([bool](Get-Command py -ErrorAction SilentlyContinue)) (Try-Version 'py' @('-3.13','--version')) $false

# Visual Studio 2026 / Build Tools
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$vsPath = $null
if (Test-Path $vswhere) {
    $vsPath = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath 2>$null
}
Report 'VS 2026 + MSVC x64' ([bool]$vsPath) ($(if ($vsPath) { $vsPath } else { 'ausente — rodar scripts/install-vs-buildtools.ps1' }))

# Clang >= 22 (do VS ou do LLVM portátil em tools/llvm)
$clangCandidates = @()
if ($vsPath) { $clangCandidates += Join-Path $vsPath 'VC\Tools\Llvm\x64\bin\clang++.exe' }
$clangCandidates += Join-Path $Tools 'llvm\bin\clang++.exe'
$clangOk = $false; $clangDetail = 'nenhum clang++ encontrado'
foreach ($c in $clangCandidates) {
    if (Test-Path $c) {
        $v = Try-Version $c '--version'
        if ($v -match 'clang version (\d+)\.') {
            $major = [int]$Matches[1]
            $clangDetail = "$c ($v)"
            if ($major -ge 22) { $clangOk = $true; break }
            $clangDetail += ' — menor que 22'
        }
    }
}
Report 'Clang >= 22' $clangOk $clangDetail

# Windows SDK
$kits = "${env:ProgramFiles(x86)}\Windows Kits\10\Include"
$sdk = if (Test-Path $kits) { (Get-ChildItem $kits -Directory | Sort-Object Name | Select-Object -Last 1).Name } else { $null }
Report 'Windows SDK' ([bool]$sdk) ($(if ($sdk) { $sdk } else { 'ausente' }))

# SDK do ReXGlue (submódulo)
$sdkSrc = Join-Path $Root 'third_party\rexglue-sdk'
$tag = (git -C $sdkSrc describe --tags 2>$null)
Report 'ReXGlue SDK (submódulo)' ($tag -eq 'v0.14.0') ("third_party/rexglue-sdk @ $tag")
$rexglue = Join-Path $sdkSrc 'out\install\win-amd64\bin\rexglue.exe'
Report 'rexglue.exe (instalado)' (Test-Path $rexglue) $rexglue $false

# Xenia Canary (referência comportamental, nunca usado no port)
$xenia = if ($env:GENREX_XENIA) { $env:GENREX_XENIA } else { 'xenia_canary.exe (defina GENREX_XENIA)' }
Report 'Xenia Canary (baseline)' (Test-Path $xenia) $xenia $false

# Arquivos do jogo
$xex = Join-Path $Root 'assets\default.xex'
Report 'assets/default.xex' (Test-Path $xex) ($(if (Test-Path $xex) { 'presente' } else { 'ausente — ver docs/BLOCKERS.md' }))

# Disco
$free = [math]::Round((Get-PSDrive C).Free / 1GB, 1)
Report 'Espaço livre em C:' ($free -ge 40) "$free GB (recomendado >= 40 GB)" $false

Write-Host ''
if ($fail -eq 0) { Write-Host 'Ambiente pronto.'; exit 0 } else { Write-Host "$fail item(ns) obrigatório(s) faltando."; exit 1 }
