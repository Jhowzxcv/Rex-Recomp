# Rex-Recomp — autor: Jhowzxcv (https://github.com/Jhowzxcv)
<#
.SYNOPSIS
  Monta dist/genrex/ com o build Release pronto para jogar nesta máquina.

.DESCRIPTION
  Copia genrex.exe e as DLLs do runtime (out/build/win-amd64/Release), um
  config padrão e um jogar.bat que aponta para a pasta do jogo. NÃO copia os
  arquivos do jogo: o executável é derivado do XEX original e a pasta dist/ é
  só local (gitignored) — nunca publicar.

  O ícone (icon.ico) é gerado do metadata/icons/title.png que o
  scripts/init-project.ps1 extrai do default.xex do jogador; o repositório não
  traz imagem do jogo.

.PARAMETER GameRoot  Pasta do jogo (padrão: assets do repositório).
.PARAMETER Build     Pasta com os binários (padrão: o build Release), ex.: out/bench/v1.
.PARAMETER Shortcut  Cria (ou atualiza) o atalho "Rex-Recomp" na área de trabalho,
                     apontando para a tela de configurações, com o ícone do jogo.
#>
[CmdletBinding()]
param([string] $GameRoot, [string] $Build, [switch] $Shortcut)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\lib\common.ps1"
$Root = Get-GenRexRoot
$src = if ($Build) { (Resolve-Path -LiteralPath $Build).Path } else { Join-Path $Root 'out\build\win-amd64\Release' }
if (-not (Test-Path (Join-Path $src 'genrex.exe'))) { throw 'Release ausente — rode scripts/build-game.ps1 -Config Release.' }
if (-not $GameRoot) { $GameRoot = Join-Path $Root 'assets' }
$GameRoot = (Resolve-Path -LiteralPath $GameRoot).Path
if (-not (Test-Path (Join-Path $GameRoot 'default.xex'))) { throw "default.xex não encontrado em $GameRoot" }

$dst = Join-Path $Root 'dist\genrex'
New-Item -ItemType Directory -Force -Path $dst | Out-Null
# Atualiza só os binários: user/ (saves), cache/, logs/ e um genrex.toml editado
# pelo jogador são preservados (antes a pasta inteira era apagada — perdia saves).
Get-ChildItem $dst -File | Where-Object { $_.Extension -in '.exe', '.dll' } | Remove-Item -Force
$files = Get-ChildItem $src -File | Where-Object { $_.Extension -in '.exe', '.dll' }
$files | Copy-Item -Destination $dst
# Pastas próprias da instalação: saves, cache e logs ficam ao lado do executável.
foreach ($d in 'user', 'cache', 'logs') { New-Item -ItemType Directory -Force -Path (Join-Path $dst $d) | Out-Null }
$cfg = @"
# genrex — configuração padrão (docs do SDK: reference/cvars.md). Pode editar.
[title]
game_root = "$(($GameRoot -replace '\\', '\\') -replace '"', '\"')"

[ui]
fullscreen = true

[hid]
drivers = "sdl3,xinput"
mnk_mode = true
"@
$cfgPath = Join-Path $dst 'genrex.toml'
if (Test-Path $cfgPath) {
    Write-Host 'genrex.toml existente preservado (configurações do jogador)'
} else {
    Set-Content -LiteralPath $cfgPath -Value $cfg -Encoding utf8
}
Remove-Item -LiteralPath (Join-Path $dst 'genrex.toml.padrao') -ErrorAction SilentlyContinue   # sobra de versões antigas
$bat = @"
@echo off
rem Rex-Recomp - autor: Jhowzxcv (https://github.com/Jhowzxcv)
rem Saves em user\, logs em logs\. Teclas: F3 debug, F4 configuracoes, F7 conquistas.
cd /d "%~dp0"
start "" genrex.exe --app.user_root="%~dp0user" --app.cache_root="%~dp0cache" --app.log_root="%~dp0logs" %*
"@
Set-Content -LiteralPath (Join-Path $dst 'jogar.bat') -Value $bat -Encoding ascii

# Ícone do jogo, da cópia do jogador (gerado por rexglue init achievements).
$icon = Join-Path $dst 'icon.ico'
$candidates = @((Join-Path $GameRoot 'metadata\icons\title.png'), (Join-Path $Root 'assets\metadata\icons\title.png'))
$titlePng = $candidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if (-not $titlePng) {
    # Instalação anterior a essa etapa do prepare-assets: extrai agora do default.xex.
    $null = Invoke-GenRexMetadata -Xex (Join-Path $GameRoot 'default.xex') -Dest (Join-Path $GameRoot 'metadata') `
        -LogDir (Get-GenRexLogDir 'package')
    $titlePng = $candidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
}
if ($titlePng) {
    ConvertTo-GenRexIcon -Png $titlePng -Ico $icon
    Write-Host "ícone do jogo: $icon"
} else {
    Write-Host 'sem metadata/icons/title.png (rode scripts/init-project.ps1): ícone padrão' -ForegroundColor Yellow
}

if ($Shortcut) {
    $launcher = Join-Path $dst 'Rex-Recomp.exe'
    if (-not (Test-Path -LiteralPath $launcher)) { throw 'Rex-Recomp.exe ausente — rode scripts/build-game.ps1 -Config Release.' }
    $lnkPath = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Rex-Recomp.lnk'
    $shell = New-Object -ComObject WScript.Shell
    $lnk = $shell.CreateShortcut($lnkPath)
    $lnk.TargetPath = $launcher
    $lnk.Arguments = ''
    $lnk.WorkingDirectory = $dst
    $lnk.IconLocation = if (Test-Path -LiteralPath $icon) { "$icon,0" } else { (Join-Path $dst 'genrex.exe') + ',0' }
    $lnk.Description = 'Rex-Recomp — configurações e jogo'
    $lnk.Save()
    Write-Host "atalho: $lnkPath"
}
$size = ($files | Measure-Object Length -Sum).Sum / 1MB
Write-Host ("[ok] {0}: {1} arquivos, {2:N1} MB (sem arquivos do jogo; jogo em {3})" -f $dst, $files.Count, $size, $GameRoot)
