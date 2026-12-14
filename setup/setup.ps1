# Rex-Recomp — autor: Jhowzxcv (https://github.com/Jhowzxcv)
<#
.SYNOPSIS
  Instalação automática do Rex-Recomp: do clone ao atalho na área de trabalho.

.DESCRIPTION
  Pré-requisito: a sua cópia do jogo em game/ (ver game/README.md).
    0. confere o Controle Inteligente de Aplicativos do Windows 11: ligado, ele
       bloqueia os programas compilados aqui (sem assinatura) e o setup para antes
       de gastar tempo (docs/INSTALL.md, "Problemas comuns");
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
.PARAMETER IgnoreSmartAppControl  Segue mesmo com o Controle Inteligente de
                       Aplicativos ligado (se a leitura do Windows estiver errada).
#>
[CmdletBinding()]
param([string] $GameSource, [switch] $NoShortcut, [switch] $IgnoreSmartAppControl)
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

# Controle Inteligente de Aplicativos (Smart App Control, Windows 11): 0 desligado,
# 1 ligado, 2 avaliação. Ligado, o Windows recusa todo executável sem assinatura
# conhecida, inclusive os compilados neste PC (rexglue.exe, genrex.exe), com o
# código 0xC0E90002 (STATUS_SYSTEM_INTEGRITY_POLICY_VIOLATION). GENREX_SAC_STATE
# substitui a leitura nos testes do setup.
function Get-SmartAppControlState {
    if ($env:GENREX_SAC_STATE) { return [int]$env:GENREX_SAC_STATE }
    try {
        return [int](Get-ItemPropertyValue -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\CI\Policy' `
            -Name 'VerifiedAndReputablePolicyState' -ErrorAction Stop)
    } catch {
        return 0   # sem a chave: Windows 10 ou Windows 11 sem o recurso
    }
}

$SmartAppControlHelp = 'Desligue em Segurança do Windows > Controle de aplicativos e do navegador > ' +
    'Configurações do Controle Inteligente de Aplicativos > Desativado. Atenção: em várias versões do ' +
    'Windows 11 ele só volta a ser ligado reinstalando o Windows. O Windows Defender (ou outro ' +
    'antivírus) continua protegendo. Detalhes: docs/INSTALL.md, "Problemas comuns".'

# Dica para falhas conhecidas, a partir do texto ou do código do erro.
function Get-FailureHint([string] $Text) {
    if ($Text -match '0xC0E90002|-1058471934|3236495362') {
        return "O Windows bloqueou um programa compilado neste PC (Controle Inteligente de Aplicativos). $SmartAppControlHelp"
    }
    return ''
}

if (-not $env:GENREX_SETUP_CHECKED) {
    $sac = Get-SmartAppControlState
    if ($sac -eq 1 -and -not $IgnoreSmartAppControl) {
        Write-Host ''
        Write-Host '[ERRO] O Controle Inteligente de Aplicativos do Windows está ligado.' -ForegroundColor Red
        Write-Host 'Ele bloqueia programas sem assinatura digital conhecida, e os programas do Rex-Recomp'
        Write-Host 'são compilados aqui no seu PC, sem essa assinatura: a instalação falharia no meio.'
        Write-Host $SmartAppControlHelp
        Write-Host 'Depois de desligar, rode o setup de novo.'
        exit 3
    }
    if ($sac -eq 2) {
        Write-Host '[aviso] O Controle Inteligente de Aplicativos está em avaliação: se o Windows ligá-lo' -ForegroundColor Yellow
        Write-Host '        depois, o jogo deixa de abrir (ver docs/INSTALL.md, "Problemas comuns").' -ForegroundColor Yellow
    }
}

# --- 1. Programas básicos (ainda no PowerShell que veio com o Windows) ---------
if ($PSVersionTable.PSVersion.Major -lt 7) {
    Write-Host 'Rex-Recomp — instalação automática' -ForegroundColor Green
    Write-Stage 'Programas básicos (Git, Python 3.13, PowerShell 7)'
    if (-not (Test-Command 'git')) { Install-WithWinget 'Git.Git' 'Git' }
    if (-not (Test-Python313)) { Install-WithWinget 'Python.Python.3.13' 'Python 3.13' }
    if (-not (Test-Command 'pwsh')) { Install-WithWinget 'Microsoft.PowerShell' 'PowerShell 7' }
    Write-Host '[ok] Git, Python 3.13 e PowerShell 7'
    # O resto roda no PowerShell 7, como os scripts do projeto. Sem -ExecutionPolicy:
    # o padrão do PowerShell 7 (RemoteSigned) já roda os scripts de um clone.
    $forward = @('-NoProfile', '-File', $PSCommandPath)
    if ($GameSource) { $forward += @('-GameSource', $GameSource) }
    if ($NoShortcut) { $forward += '-NoShortcut' }
    if ($IgnoreSmartAppControl) { $forward += '-IgnoreSmartAppControl' }
    $env:GENREX_SETUP_CHECKED = '1'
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
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)

# Barra de progresso: geral (Id 1) e da etapa (Id 2). O peso de cada etapa é a
# parte do tempo que ela levou numa instalação do zero (T-026): compilar o SDK e
# o jogo é quase tudo. Nas compilações, a etapa segue o contador do Ninja.
$script:WeightDone = 0.0
$script:WeightTotal = 100.0

function Show-Progress([string] $Step, [double] $Weight, [double] $Fraction, [string] $Detail) {
    $f = [Math]::Max(0.0, [Math]::Min(1.0, $Fraction))
    $overall = [int][Math]::Min(100, ($script:WeightDone + $Weight * $f) * 100 / $script:WeightTotal)
    $elapsed = (Get-Date) - $started
    $status = '{0}%   {1}   ({2:mm\:ss})' -f $overall, $Step, $elapsed
    Write-Progress -Id 1 -Activity 'Instalando o Rex-Recomp' -Status $status -PercentComplete $overall
    if ($Detail) {
        Write-Progress -Id 2 -ParentId 1 -Activity 'Etapa' -Status $Detail -PercentComplete ([int]($f * 100))
    }
}

function Complete-Step([double] $Weight) {
    $script:WeightDone += $Weight
    Write-Progress -Id 2 -ParentId 1 -Activity ' ' -Completed
}

# Último "[N/M]" do Ninja no log mais novo de logs\build que casa com $Pattern.
function Get-NinjaProgress([string] $Pattern, [datetime] $Since) {
    $log = Get-ChildItem -LiteralPath (Join-Path $Root 'logs\build') -Filter $Pattern -ErrorAction SilentlyContinue |
        Where-Object { $_.CreationTime -ge $Since.AddSeconds(-5) } |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if (-not $log) { return $null }
    $lines = @(Get-Content -LiteralPath $log.FullName -Tail 60 -ErrorAction SilentlyContinue)
    for ($i = $lines.Count - 1; $i -ge 0; $i--) {
        if ($lines[$i] -match '^\[(\d+)/(\d+)\]') { return @([int]$Matches[1], [int]$Matches[2]) }
    }
    return $null
}

# Rodadas do Ninja no log: uma nova começa quando a contagem recomeça (N cai ou
# M muda). Devolve @(rodadas, N, M da última) ou $null.
function Get-NinjaSessions([string] $Pattern, [datetime] $Since) {
    $log = Get-ChildItem -LiteralPath (Join-Path $Root 'logs\build') -Filter $Pattern -ErrorAction SilentlyContinue |
        Where-Object { $_.CreationTime -ge $Since.AddSeconds(-5) } |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if (-not $log) { return $null }
    $sessions = 0; $n = 0; $m = 0
    foreach ($hit in @(Select-String -LiteralPath $log.FullName -Pattern '^\[(\d+)/(\d+)\]' -ErrorAction SilentlyContinue)) {
        $cn = [int]$hit.Matches[0].Groups[1].Value
        $cm = [int]$hit.Matches[0].Groups[2].Value
        if ($sessions -eq 0 -or $cm -ne $m -or $cn -lt $n) { $sessions++ }
        $n = $cn; $m = $cm
    }
    if ($sessions -eq 0) { return $null }
    return @($sessions, $n, $m)
}

function Get-FolderBytes([string] $Path) {
    $sum = (Get-ChildItem -LiteralPath $Path -Recurse -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
    if ($sum) { return [double]$sum }
    return 0.0
}

# Fração por tempo, para etapas sem contador: sobe até 95% no tempo esperado.
function Get-TimeFraction([double] $Seconds, [double] $Expected) {
    return [Math]::Min(0.95, $Seconds / $Expected)
}

# Roda um script do projeto em segundo plano e atualiza a barra enquanto ele
# trabalha. $Fraction recebe (segundos, início) e devolve @(fração 0..1, texto).
function Invoke-Step([string] $Name, [double] $Weight, [string] $Script, [hashtable] $Params, [scriptblock] $Fraction) {
    Write-Stage $Name
    $stepStart = Get-Date
    Show-Progress $Name $Weight 0 $null
    $job = Start-ThreadJob -ArgumentList $Script, $Params -ScriptBlock {
        param($path, $arguments)
        $ProgressPreference = 'SilentlyContinue'   # só as barras do setup aparecem
        $global:LASTEXITCODE = 0
        & $path @arguments
        "__GENREX_EXIT__=$LASTEXITCODE"
    }
    $exit = $null
    try {
        while ($true) {
            foreach ($item in @(Receive-Job -Job $job)) {
                if ($item -is [string] -and $item.StartsWith('__GENREX_EXIT__=')) { $exit = [int]$item.Substring(16) }
                else { $item | Out-Host }
            }
            if ($job.State -notin 'NotStarted', 'Running') { break }
            $result = @(0.0, $null)
            if ($Fraction) { $result = @(& $Fraction ((Get-Date) - $stepStart).TotalSeconds $stepStart) }
            Show-Progress $Name $Weight $result[0] $result[1]
            Start-Sleep -Milliseconds 500
        }
        foreach ($item in @(Receive-Job -Job $job -ErrorAction Stop)) {
            if ($item -is [string] -and $item.StartsWith('__GENREX_EXIT__=')) { $exit = [int]$item.Substring(16) }
            else { $item | Out-Host }
        }
    } catch {
        Stop-Setup ("$Name — $($_.Exception.Message) " + (Get-FailureHint $_.Exception.Message)).Trim()
    } finally {
        Remove-Job -Job $job -Force -ErrorAction SilentlyContinue
    }
    if ($null -eq $exit) { Stop-Setup "$Name parou sem terminar. Detalhes: $transcript" }
    if ($exit -ne 0) { Stop-Setup ("$Name falhou (código $exit). " + (Get-FailureHint "$exit") + " Detalhes: $transcript") }
    Complete-Step $Weight
}

function Skip-Step([string] $Name, [double] $Weight, [string] $Why) {
    Write-Stage $Name
    Write-Host "[ok] $Why"
    Complete-Step $Weight
}

Push-Location $Root
try {
    # Pesos (somam 100): ferramentas 3, SDK 35, jogo 6, recompilação 8, compilação 46, pacote 2.
    $name = 'ReXGlue SDK (submódulo)'
    if (Test-Path (Join-Path $Root 'third_party\rexglue-sdk\CMakeLists.txt')) {
        Skip-Step $name 0 'já baixado'
    } else {
        Write-Stage $name
        if (-not (Test-Path (Join-Path $Root '.git'))) {
            Stop-Setup 'o projeto não veio de um "git clone" e o SDK é um submódulo. Baixe com: git clone --recurse-submodules https://github.com/Jhowzxcv/Rex-Recomp'
        }
        git -C $Root submodule update --init --recursive
        if ($LASTEXITCODE -ne 0) { Stop-Setup "o git não baixou o SDK (código $LASTEXITCODE)." }
    }

    $name = 'Visual Studio Build Tools (MSVC, Clang, Windows SDK)'
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    $vs = $null
    if (Test-Path $vswhere) {
        $vs = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 `
            Microsoft.VisualStudio.Component.VC.Llvm.Clang -property installationPath
    }
    if ($vs) {
        Skip-Step $name 0 "já instalado: $vs"
    } else {
        Write-Host 'Vai abrir o instalador oficial da Microsoft: aceite o UAC e a licença na tela.' -ForegroundColor Yellow
        Invoke-Step $name 0 (Join-Path $Root 'scripts\install-vs-buildtools.ps1') @{} {
            param($s) @(0.0, 'aguardando o instalador da Microsoft (download e instalação)')
        }
    }

    $name = 'Ferramentas de build (CMake e Ninja portáteis)'
    if ((Test-Path (Join-Path $Root 'tools\cmake\bin\cmake.exe')) -and (Test-Path (Join-Path $Root 'tools\ninja\ninja.exe'))) {
        Skip-Step $name 3 'já baixadas'
    } else {
        Invoke-Step $name 3 (Join-Path $Root 'scripts\setup-toolchain.ps1') @{ Only = @('cmake', 'ninja') } {
            param($s) @((Get-TimeFraction $s 25), 'baixando e conferindo o hash')
        }
    }

    $name = 'Compilando o ReXGlue SDK (só na primeira vez)'
    if (Test-Path (Join-Path $Root 'third_party\rexglue-sdk\out\install\win-amd64\bin\rexglue.exe')) {
        Skip-Step $name 35 'já compilado'
    } else {
        Invoke-Step $name 35 (Join-Path $Root 'scripts\build-sdk.ps1') @{ Config = @('Release') } {
            param($s, $since)
            $n = Get-NinjaProgress 'sdk-install-Release-*.log' $since
            if ($n -and $n[1] -gt 0) { @((0.43 + 0.57 * $n[0] / $n[1]), ('compilando: arquivo {0} de {1}' -f $n[0], $n[1])) }
            else { @([Math]::Min(0.42, 0.43 * $s / 105), 'configurando') }
        }
    }

    $name = 'Arquivos do jogo (pasta game/)'
    if (Test-Path (Join-Path $Root 'assets\default.xex')) {
        Skip-Step $name 6 'já em assets/'
    } else {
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
            Write-Stage $name
            Stop-Setup 'nenhum jogo em game/. Coloque lá a imagem do disco (.iso) ou a pasta do jogo com o default.xex (ver game/README.md).' 2
        }
        Write-Host "jogo: $source"
        $script:SourceBytes = if (Test-Path -LiteralPath $source -PathType Leaf) { [double](Get-Item -LiteralPath $source).Length } else { Get-FolderBytes $source }
        Invoke-Step $name 6 (Join-Path $Root 'scripts\prepare-assets.ps1') @{ Source = $source } {
            param($s)
            $copied = Get-FolderBytes (Join-Path $Root 'assets')
            $f = [Math]::Min(1.0, $copied / [Math]::Max(1.0, $script:SourceBytes))
            if ($f -lt 0.99) { @((0.75 * $f), ('copiando: {0:N1} de {1:N1} GB' -f ($copied / 1GB), ($script:SourceBytes / 1GB))) }
            else { @((0.75 + [Math]::Min(0.2, $s / 200)), 'conferindo os arquivos e extraindo conquistas e ícone') }
        }
    }

    Invoke-Step 'Recompilando o código do jogo (PowerPC -> C++)' 8 (Join-Path $Root 'scripts\codegen.ps1') @{} {
        param($s) @((Get-TimeFraction $s 60), 'traduzindo e validando ~122 mil funções')
    }

    Invoke-Step 'Compilando o Rex-Recomp' 46 (Join-Path $Root 'scripts\build-game.ps1') @{ Config = @('Release') } {
        param($s, $since)
        # Medido do zero (T-026): configurar ~25% do tempo; 1ª rodada do Ninja (bibliotecas
        # do SDK) ~25%; 2ª (o jogo) ~50%, e ela termina em ~56% do total que anuncia.
        $r = Get-NinjaSessions 'game-Release-*.log' $since
        if (-not $r -or $r[2] -le 0) { @([Math]::Min(0.24, 0.25 * $s / 71), 'configurando') }
        elseif ($r[0] -le 1) { @((0.25 + 0.25 * $r[1] / $r[2]), ('compilando as bibliotecas: arquivo {0} de {1}' -f $r[1], $r[2])) }
        else { @((0.5 + 0.5 * [Math]::Min(1.0, $r[1] / (0.56 * $r[2]))), ('compilando o jogo: arquivo {0}' -f $r[1])) }
    }

    $packageParams = @{}
    if (-not $NoShortcut) { $packageParams.Shortcut = $true }
    Invoke-Step 'Montando o jogo e o atalho' 2 (Join-Path $Root 'scripts\package-dist.ps1') $packageParams {
        param($s) @((Get-TimeFraction $s 10), 'copiando o jogo e criando o atalho')
    }

    Write-Progress -Id 1 -Activity 'Instalando o Rex-Recomp' -Completed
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