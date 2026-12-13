<#
.SYNOPSIS
  Baixa e instala as ferramentas portáteis do projeto em tools/, com versões e
  SHA-256 fixados. Não precisa de administrador e não altera o sistema.

.DESCRIPTION
  Instala: CMake, Ninja, Ghidra, a extensão XEXLoaderWV, o 7-Zip e o JDK 25 (para o Ghidra). O LLVM 23.1.7
  portátil (~900 MB) só entra com -Only llvm (plano B do D-003).
  NÃO instala o Visual Studio 2026 Build Tools (MSVC + Windows SDK + Clang 22+):
  esse exige aceitar a licença da Microsoft e elevação (UAC) — ver
  docs/BLOCKERS.md e scripts/install-vs-buildtools.ps1.

  Os hashes vêm do campo "digest" das releases oficiais no GitHub.
  Um hash divergente aborta a instalação e apaga o download.

.PARAMETER Only
  Lista opcional de componentes (cmake, ninja, ghidra, xexloader, 7zr, 7zip, jdk, llvm).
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
    # 7-Zip 26.06 (fonte: 7-zip.org/download.html aponta para github.com/ip7z/7zip).
    # O 7zr.exe só lê .7z; serve para abrir o instalador, que traz 7z.exe + 7z.dll
    # (este lê RAR, inclusive RAR5 com senha). Nada é instalado no sistema.
    '7zr' = @{
        Url    = 'https://github.com/ip7z/7zip/releases/download/26.06/7zr.exe'
        Sha256 = 'e80db2dad715a6c5adabe292d31ed54e11f4e9b99ca349827b50573b175891bc'
        Dest   = '7zr'            # tools/7zr/7zr.exe
        Strip  = $false
        KeepZip = $true
    }
    '7zip' = @{
        Url    = 'https://github.com/ip7z/7zip/releases/download/26.06/7z2606-x64.exe'
        Sha256 = '9b697f65ecc2d9b0152f5ee96d72dde522a7827690349d9307935dacf40f42ec'
        Dest   = '7zip'           # tools/7zip/7z.exe
        Strip  = $false
        Via7zr = $true
    }
    # JDK 25 portátil (Eclipse Temurin, github.com/adoptium/temurin25-binaries):
    # o Ghidra 12.2 exige Java >= 25 (Ghidra/application.properties:
    # application.java.min=25) e a máquina só tem o 23. Só o Ghidra usa (JAVA_HOME
    # dentro de scripts/ghidra-analyze.ps1); o Java do sistema não muda.
    jdk = @{
        Url    = 'https://github.com/adoptium/temurin25-binaries/releases/download/jdk-25.0.5.1%2B2/OpenJDK25U-jdk_x64_windows_hotspot_25.0.5.1_2.zip'
        Sha256 = '849d380ab0a64d9098e7d3a2de28beb73841c3b255c8284f019ccd8748c5eb5b'
        Dest   = 'jdk'            # tools/jdk/bin/java.exe
        Strip  = $true
    }
    # Só com -Only llvm: é o plano B do D-003, para quando o Clang do VS for < 22.
    llvm = @{
        Url    = 'https://github.com/llvm/llvm-project/releases/download/llvmorg-23.1.7/clang%2Bllvm-23.1.7-x86_64-pc-windows-msvc.tar.xz'
        Sha256 = '3e54d03209f260e806a303304766ce1c8451b931f846fbfb94938416c632eac0'
        Dest   = 'llvm'           # tools/llvm/bin/clang++.exe
        Strip  = $true
        OptIn  = $true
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

# "-Only 7zr,7zip" chega como um texto só via "pwsh -File": separa por vírgula e
# recusa nomes desconhecidos (antes nada casava e o script terminava "com sucesso").
$Only = @($Only | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
$unknown = @($Only | Where-Object { $Components.Keys -notcontains $_ })
if ($unknown) { throw "componente desconhecido: $($unknown -join ', ') (válidos: $($Components.Keys -join ', '))" }

foreach ($name in $Components.Keys) {
    if ($Only -and ($Only -notcontains $name)) { continue }
    $c = $Components[$name]
    if ($c.OptIn -and -not $Only) { continue }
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
        if ($c.Via7zr) {
            New-Item -ItemType Directory -Force -Path $tmp | Out-Null
            & (Join-Path $Tools '7zr\7zr.exe') x $zip "-o$tmp" -y | Out-Null
            if ($LASTEXITCODE -ne 0) { throw "7zr falhou ($LASTEXITCODE) em $zip" }
        } elseif ($zip -like '*.tar.*') {
            New-Item -ItemType Directory -Force -Path $tmp | Out-Null
            & "$env:SystemRoot\System32\tar.exe" -xf $zip -C $tmp
            if ($LASTEXITCODE -ne 0) { throw "tar falhou ($LASTEXITCODE) em $zip" }
        } else {
            Expand-Archive -Path $zip -DestinationPath $tmp -Force
        }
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
if (Test-Path (Join-Path $Tools 'llvm\bin\clang++.exe')) {
    Write-Host "  `$env:PATH = '$Tools\llvm\bin;' + `$env:PATH   # depois do VsDevShell, para o clang 23 vencer o do VS"
}
