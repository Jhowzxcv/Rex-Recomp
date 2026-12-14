# Rex-Recomp — autor: Jhowzxcv (https://github.com/Jhowzxcv)
<#
.SYNOPSIS
  Instalação automática do Rex-Recomp: do clone ao atalho na área de trabalho.

.DESCRIPTION
  Pré-requisito: a sua cópia do jogo em game/ (ver game/README.md).
    1. confere Git, Python 3.13 e PowerShell 7 (oferece instalar pelo winget);
    2. baixa o ReXGlue SDK (submódulo do git);
    3. instala o Visual Studio Build Tools se faltar (instalador oficial: aceite o
       UAC e a licença na tela);
    4. baixa CMake e Ninja portáteis (hash conferido);
    5. compila o ReXGlue SDK (Release);
    6. copia o jogo de game/ para assets/ e extrai conquistas e ícone;
    7. recompila o código do jogo (PowerPC -> C++) e compila o Rex-Recomp;
    8. monta dist/genrex/ e cria o atalho "Rex-Recomp" na área de trabalho.
  Cada etapa pula o que já está pronto: se algo falhar, corrija e rode de novo.
  O mesmo processo, passo a passo, está em docs/INSTALL.md.

  Este arquivo roda no Windows PowerShell 5.1 até o passo 1 e depois continua no
  PowerShell 7; por isso evita sintaxe exclusiva do 7.

.PARAMETER GameSource  ISO ou pasta do jogo (padrão: o que estiver em game/).
.PARAMETER NoShortcut  Não cria o atalho na área de trabalho.
#>
[CmdletBinding()]
param([string] $GameSource, [switch] $NoShortcut)
$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot

function Write-Stage([string] $Text) {
    Write-Host ''
    Write-Host "== $Text" -ForegroundColor Cyan
}

function Stop-Setup([string] $Text, [int] $Code = 1) {
    Write-Host ''
    Write-Host "[ERRO] $Text" -ForegroundColor Red
    Write-Host 'Corrija e rode o setup de novo: as etapas prontas são puladas.'
    exit $Code
}

function Test-Command([string] $Name) { [bool](Get-Command $Name -ErrorAction SilentlyContinue) }

function Test-Python313 {
    if (-not (Test-Command 'py')) { return $false }
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $version = (& py -3.13 --version 2>&1 | Out-String)
        return ($LASTEXITCODE -eq 0 -and $version -match '3\.13')
    } catch {
        return $false
    } finally {
        $ErrorActionPreference = $previous
    }
}

# Instala pelo winget (fonte oficial), com a confirmação da pessoa. As licenças são
# aceitas por ela, nas telas do próprio winget.
function Install-WithWinget([string] $Id, [string] $What) {
    if (-not (Test-Command 'winget')) {
        Stop-Setup "$What não está instalado e o winget não está disponível. Instale $What e rode de novo (docs/INSTALL.md)."
    }
    $answer = Read-Host "$What não encontrado. Instalar pelo winget agora? (S/N)"
    if ($answer -notmatch '^[sSyY]') { Stop-Setup "$What é necessário." }
    & winget install --id $Id --exact --source winget
    if ($LASTEXITCODE -ne 0) { Stop-Setup "o winget não instalou $What (código $LASTEXITCODE)." }
    # Recarrega o PATH sem precisar abrir outro terminal.
    $env:PATH = [Environment]::GetEnvironmentVariable('PATH', 'Machine') + ';' +
                [Environment]::GetEnvironmentVariable('PATH', 'User')
}

# --- 1. Programas básicos (ainda no PowerShell que veio com o Windows) ---------
if ($PSVersionTable.PSVersion.Major -lt 7) {
    Write-Host 'Rex-Recomp — instalação automática' -ForegroundColor Green
    Write-Stage 'Programas básicos (Git, Python 3.13, PowerShell 7)'
    if (-not (Test-Command 'git')) { Install-WithWinget 'Git.Git' 'Git' }
    if (-not (Test-Python313)) { Install-WithWinget 'Python.Python.3.13' 'Python 3.13' }
    if (-not (Test-Command 'pwsh')) { Install-WithWinget 'Microsoft.PowerShell' 'PowerShell 7' }
    Write-Host '[ok] Git, Python 3.13 e PowerShell 7'
    # O resto roda no PowerShell 7, como os scripts do projeto.
    $forward = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $PSCommandPath)
    if ($GameSource) { $forward += @('-GameSource', $GameSource) }
    if ($NoShortcut) { $forward += '-NoShortcut' }
    & pwsh @forward
    exit $LASTEXITCODE
}

# --- PowerShell 7 daqui em diante ------------------------------------------------
if (-not (Test-Command 'git')) { Stop-Setup 'Git não encontrado.' }
if (-not (Test-Python313)) { Stop-Setup 'Python 3.13 não encontrado (comando "py -3.13").' }

$logDir = Join-Path $Root 'logs\setup'
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$transcript = Join-Path $logDir ('setup-{0}.log' -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
Start-Transcript -Path $transcript | Out-Null
$started = Get-Date

function Invoke-Step([string] $Name, [scriptblock] $Body) {
    Write-Stage $Name
    $global:LASTEXITCODE = 0
    try {
        & $Body
    } catch {
        Stop-Setup "$Name — $($_.Exception.Message)"
    }
    if ($LASTEXITCODE -ne 0) { Stop-Setup "$Name falhou (código $LASTEXITCODE). Detalhes: $transcript" }
}

Push-Location $Root
try {
    Invoke-Step 'ReXGlue SDK (submódulo)' {
        if (Test-Path (Join-Path $Root 'third_party\rexglue-sdk\CMakeLists.txt')) {
            Write-Host '[ok] já baixado'
            return
        }
        if (-not (Test-Path (Join-Path $Root '.git'))) {
            throw 'o projeto não veio de um "git clone" e o SDK é um submódulo. Baixe com: git clone --recurse-submodules https://github.com/Jhowzxcv/Rex-Recomp'
        }
        git -C $Root submodule update --init --recursive
    }

    Invoke-Step 'Visual Studio Build Tools (MSVC, Clang, Windows SDK)' {
        $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
        $vs = $null
        if (Test-Path $vswhere) {
            $vs = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 `
                Microsoft.VisualStudio.Component.VC.Llvm.Clang -property installationPath
        }
        if ($vs) {
            Write-Host "[ok] já instalado: $vs"
            return
        }
        Write-Host 'Vai abrir o instalador oficial da Microsoft: aceite o UAC e a licença na tela.' -ForegroundColor Yellow
        & (Join-Path $Root 'scripts\install-vs-buildtools.ps1')
    }

    Invoke-Step 'Ferramentas de build (CMake e Ninja portáteis)' {
        $cmake = Join-Path $Root 'tools\cmake\bin\cmake.exe'
        $ninja = Join-Path $Root 'tools\ninja\ninja.exe'
        if ((Test-Path $cmake) -and (Test-Path $ninja)) {
            Write-Host '[ok] já baixadas'
            return
        }
        & (Join-Path $Root 'scripts\setup-toolchain.ps1') -Only cmake, ninja
    }

    Invoke-Step 'Compilando o ReXGlue SDK (só na primeira vez; demora alguns minutos)' {
        if (Test-Path (Join-Path $Root 'third_party\rexglue-sdk\out\install\win-amd64\bin\rexglue.exe')) {
            Write-Host '[ok] já compilado'
            return
        }
        & (Join-Path $Root 'scripts\build-sdk.ps1') -Config Release
    }

    Invoke-Step 'Arquivos do jogo (pasta game/)' {
        if (Test-Path (Join-Path $Root 'assets\default.xex')) {
            Write-Host '[ok] já em assets/'
            return
        }
        $source = $GameSource
        if (-not $source) {
            $gameDir = Join-Path $Root 'game'
            $image = Get-ChildItem -LiteralPath $gameDir -File -Recurse -ErrorAction SilentlyContinue |
                Where-Object { $_.Extension -in '.iso', '.xiso' } | Select-Object -First 1
            if ($image) {
                $source = $image.FullName
            } else {
                $xex = Get-ChildItem -LiteralPath $gameDir -File -Recurse -Filter 'default.xex' -ErrorAction SilentlyContinue |
                    Select-Object -First 1
                if ($xex) { $source = $xex.DirectoryName }
            }
        }
        if (-not $source) {
            throw 'nenhum jogo em game/. Coloque lá a imagem do disco (.iso) ou a pasta do jogo com o default.xex (ver game/README.md).'
        }
        Write-Host "jogo: $source"
        & (Join-Path $Root 'scripts\prepare-assets.ps1') -Source $source
    }

    Invoke-Step 'Recompilando o código do jogo (PowerPC -> C++)' {
        & (Join-Path $Root 'scripts\codegen.ps1')
    }

    Invoke-Step 'Compilando o Rex-Recomp (na primeira vez demora)' {
        & (Join-Path $Root 'scripts\build-game.ps1') -Config Release
    }

    Invoke-Step 'Montando o jogo e o atalho' {
        if ($NoShortcut) {
            & (Join-Path $Root 'scripts\package-dist.ps1')
        } else {
            & (Join-Path $Root 'scripts\package-dist.ps1') -Shortcut
        }
    }

    $minutes = [Math]::Round(((Get-Date) - $started).TotalMinutes, 1)
    Write-Host ''
    Write-Host "[PRONTO] Rex-Recomp instalado em $minutes min." -ForegroundColor Green
    if ($NoShortcut) {
        Write-Host "Para jogar: $(Join-Path $Root 'dist\genrex\Rex-Recomp.exe')"
    } else {
        Write-Host 'Para jogar: atalho "Rex-Recomp" na área de trabalho.'
    }
    Write-Host "Registro desta instalação: $transcript"
} finally {
    Pop-Location
    Stop-Transcript | Out-Null
}
exit 0
