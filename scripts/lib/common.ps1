<#
  Funções comuns aos scripts do projeto. Uso: . "$PSScriptRoot\lib\common.ps1"
#>

# Acentos corretos na saída de Python e de programas nativos.
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$env:PYTHONIOENCODING = 'utf-8'

# $PSScriptRoot aqui é scripts\lib (vale também quando o arquivo é dot-sourced).
$script:GenRexRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)

function Get-GenRexRoot { $script:GenRexRoot }

# Pasta de log por assunto (logs/<Area>), criada se faltar. logs/ é gitignored.
# GENREX_LOG_ROOT desvia os logs (os testes usam uma pasta temporária).
function Get-GenRexLogDir([string] $Area) {
    $base = if ($env:GENREX_LOG_ROOT) { $env:GENREX_LOG_ROOT } else { Join-Path $script:GenRexRoot 'logs' }
    $dir = Join-Path $base $Area
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $dir
}

function Get-GenRexStamp { Get-Date -Format 'yyyyMMdd-HHmmss' }

# rexglue.exe. Preferência: o do build do submódulo (out/win-amd64/<cfg>), porque
# com ele o `rexglue init` reconhece a árvore-fonte dentro do projeto e grava
# REXSDK_DIR=third_party/rexglue-sdk nos presets (D-002). O instalado serve para
# o resto (vfs dump, list shim).
function Get-RexglueExe([switch] $PreferInstall) {
    $sdk = Join-Path $script:GenRexRoot 'third_party\rexglue-sdk'
    $build = @('Release', 'RelWithDebInfo', 'Debug') |
        ForEach-Object { Join-Path $sdk "out\win-amd64\$_\rexglue.exe" }
    $install = Join-Path $sdk 'out\install\win-amd64\bin\rexglue.exe'
    $order = if ($PreferInstall) { @($install) + $build } else { $build + @($install) }
    foreach ($p in $order) { if (Test-Path -LiteralPath $p) { return $p } }
    throw 'rexglue.exe não encontrado — rode scripts/build-sdk.ps1.'
}

# Ambiente x64 do VS 2026 + Clang do VS + CMake/Ninja fixados em tools/.
function Enter-GenRexDevShell([int] $Jobs = [Environment]::ProcessorCount) {
    $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
    $vs = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if (-not $vs) { throw 'VS 2026 com MSVC x64 não encontrado (scripts/install-vs-buildtools.ps1).' }
    # Os .bat do VS chamam "vswhere.exe" sem caminho; com a pasta do instalador no
    # PATH some o aviso "'vswhere.exe' não é reconhecido" de todo build.
    $env:PATH = (Split-Path -Parent $vswhere) + ';' + $env:PATH
    & (Join-Path $vs 'Common7\Tools\Launch-VsDevShell.ps1') -Arch amd64 -HostArch amd64 -SkipAutomaticLocation *>&1 | Out-Null
    $tools = Join-Path $script:GenRexRoot 'tools'
    $llvm = Join-Path $vs 'VC\Tools\Llvm\x64\bin'
    # Plano B do D-003: se o Clang do VS for < 22 e houver o LLVM portátil, usar ele
    # (antes o check-env aceitava tools/llvm, mas o build seguia com o Clang do VS).
    $portable = Join-Path $tools 'llvm\bin'
    $vsClang = Join-Path $llvm 'clang++.exe'
    $vsMajor = if (Test-Path $vsClang) { [int](((& $vsClang --version) -join ' ') -replace '^.*?clang version (\d+).*$', '$1') } else { 0 }
    if ($vsMajor -lt 22 -and (Test-Path (Join-Path $portable 'clang++.exe'))) { $llvm = $portable }
    $env:PATH = "$tools\cmake\bin;$tools\ninja;$llvm;" + $env:PATH
    $env:CMAKE_BUILD_PARALLEL_LEVEL = "$Jobs"
    [pscustomobject]@{
        VsPath = $vs
        CMake  = (cmake --version | Select-Object -First 1)
        Ninja  = (ninja --version)
        Clang  = (clang++ --version | Select-Object -First 1)
        Jobs   = $Jobs
    }
}

function Get-FreeGB([string] $Path = $script:GenRexRoot) {
    $drive = (Get-Item -LiteralPath $Path).PSDrive
    [Math]::Round((Get-PSDrive $drive.Name).Free / 1GB, 1)
}

# Roda o inspect_game.py (Python isolado, -I) e devolve o JSON como objeto.
function Invoke-InspectGame([string] $Target, [string] $JsonOut, [switch] $NoHash) {
    $py = @('-3.13', '-I', (Join-Path $script:GenRexRoot 'scripts\inspect_game.py'), $Target, '--json', $JsonOut)
    if ($NoHash) { $py += '--no-hash' }
    & py @py | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "inspect_game.py falhou ($LASTEXITCODE) em $Target" }
    Get-Content -LiteralPath $JsonOut -Raw -Encoding utf8 | ConvertFrom-Json
}

$script:GenRexTitleId = '415608AD'
function Get-GenRexTitleId { $script:GenRexTitleId }

# Um argumento na regra do CommandLineToArgvW/CRT: aspas só quando precisa, barras
# antes de aspas e no fim dobradas, aspas internas escapadas. Ex.: 'C:\Meus saves\'
# vira "C:\Meus saves\\" (sem o escape, a barra final "comia" a aspa de fechamento).
function ConvertTo-WinArgument([string] $Arg) {
    if ($Arg -eq '') { return '""' }
    if ($Arg -notmatch '[\s"]') { return $Arg }
    $sb = [Text.StringBuilder]::new('"')
    $slashes = 0
    $bs = [char]92
    foreach ($ch in $Arg.ToCharArray()) {
        if ($ch -eq $bs) { $slashes++; continue }
        if ($ch -eq [char]34) { [void]$sb.Append($bs, 2 * $slashes + 1).Append([char]34) }
        else { [void]$sb.Append($bs, $slashes).Append($ch) }
        $slashes = 0
    }
    [void]$sb.Append($bs, 2 * $slashes).Append([char]34)
    $sb.ToString()
}

function Join-WinArguments([string[]] $List) { ($List | ForEach-Object { ConvertTo-WinArgument $_ }) -join ' ' }
