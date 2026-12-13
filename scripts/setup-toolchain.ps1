<#
.SYNOPSIS
  Baixa e instala as ferramentas portáteis do projeto em tools/, com versões e
  SHA-256 fixados. Não precisa de administrador e não altera o sistema.

.DESCRIPTION
  Instala: CMake, Ninja, Ghidra e a extensão XEXLoaderWV.
  NÃO instala o Visual Studio 2026 Build Tools (MSVC + Windows SDK + Clang 22+):
  esse exige aceitar a licença da Microsoft e elevação (UAC) — ver
  docs/BLOCKERS.md e scripts/install-vs-buildtools.ps1.

  Os hashes vêm do campo "digest" das releases oficiais no GitHub.
  Um hash divergente aborta a instalação e apaga o download.

.PARAMETER Only
  Lista opcional de componentes (cmake, ninja, ghidra, xexloader).
#>
[CmdletBinding()]
param(
    [string[]] $Only
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$Root  = Split-Path -Parent $PSScriptRoot
$Tools = Join-Path $Root 'tools'
$Cache = Join-Path $Tools '_downloads'
New-Item -ItemType Directory -Force -Path $Tools, $Cache | Out-Null

# Componentes fixados. Atualizar versão = atualizar url + sha256 + dir juntos.
$Components = [ordered]@{
    cmake = @{
        Url    = 'https://github.com/Kitware/CMake/releases/download/v4.5.1/cmake-4.5.1-windows-x86_64.zip'
        Sha256 = 'bfe6eadb245dc8213e0d3feea316b520cb2aae92f5667ffd76059ba6b05c430c'
        Dest   = 'cmake'          # tools/cmake/bin/cmake.exe
        Strip  = $true            # o zip tem uma pasta-raiz; achata
    }
    ninja = @{
        Url    = 'https://github.com/ninja-build/ninja/releases/download/v1.13.2/ninja-win.zip'
        Sha256 = '07fc8261b42b20e71d1720b39068c2e14ffcee6396b76fb7a795fb460b78dc65'
        Dest   = 'ninja'          # tools/ninja/ninja.exe
        Strip  = $false
    }
    ghidra = @{
        Url    = 'https://github.com/NationalSecurityAgency/ghidra/releases/download/Ghidra_12.2_build/ghidra_12.2_PUBLIC_20261016.zip'
        Sha256 = '2c2cd776db3c1f6a097ba418922378ac3649cadd5e844a6f5f088ae628a7be67'
        Dest   = 'ghidra'         # tools/ghidra/ghidraRun.bat
        Strip  = $true
    }
    xexloader = @{
        Url    = 'https://github.com/zeroKilo/XEXLoaderWV/releases/download/12.2/ghidra_12.2_PUBLIC_20261117_XEXLoaderWV.zip'
        Sha256 = '80fa8cf85b02ade7ab9160fed27a73bc40b98109219546df1a74c232289c696e'
        Dest   = 'ghidra-extensions' # zip da extensão; instalar pelo Ghidra (File > Install Extensions)
        Strip  = $false
        KeepZip = $true
    }
}

function Get-Verified([string] $Url, [string] $Sha256) {
    $file = Join-Path $Cache ([IO.Path]::GetFileName($Url))
    if (Test-Path $file) {
        $have = (Get-FileHash -Algorithm SHA256 $file).Hash.ToLower()
        if ($have -eq $Sha256) { return $file }
        Remove-Item -Force $file
    }
    Write-Host "  baixando $Url"
    Invoke-WebRequest -Uri $Url -OutFile $file -UseBasicParsing
    $got = (Get-FileHash -Algorithm SHA256 $file).Hash.ToLower()
    if ($got -ne $Sha256) {
        Remove-Item -Force $file
        throw "SHA-256 divergente para $Url`n  esperado $Sha256`n  obtido   $got"
    }
    return $file
}

foreach ($name in $Components.Keys) {
    if ($Only -and ($Only -notcontains $name)) { continue }
    $c = $Components[$name]
    $dest = Join-Path $Tools $c.Dest
    $stamp = Join-Path $dest '.installed-sha256'
    if ((Test-Path $stamp) -and ((Get-Content $stamp -Raw).Trim() -eq $c.Sha256)) {
        Write-Host "[ok] $name já instalado"
        continue
    }
    Write-Host "[..] $name"
    $zip = Get-Verified $c.Url $c.Sha256
    if (Test-Path $dest) { Remove-Item -Recurse -Force $dest }
    New-Item -ItemType Directory -Force -Path $dest | Out-Null
    if ($c.KeepZip) {
        Copy-Item $zip $dest
    } else {
        $tmp = Join-Path $Cache "_x_$name"
        if (Test-Path $tmp) { Remove-Item -Recurse -Force $tmp }
        Expand-Archive -Path $zip -DestinationPath $tmp -Force
        $src = $tmp
        if ($c.Strip) {
            $dirs = @(Get-ChildItem $tmp -Directory)
            if ($dirs.Count -eq 1) { $src = $dirs[0].FullName }
        }
        Get-ChildItem -Force $src | Move-Item -Destination $dest
        Remove-Item -Recurse -Force $tmp
    }
    Set-Content -Path $stamp -Value $c.Sha256 -NoNewline
    Write-Host "[ok] $name -> $dest"
}

Write-Host ''
Write-Host 'Para usar nesta sessão:'
Write-Host "  `$env:PATH = '$Tools\cmake\bin;$Tools\ninja;' + `$env:PATH"
