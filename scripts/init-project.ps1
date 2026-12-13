<#
.SYNOPSIS
  Cria o projeto ReXGlue "genrex" na raiz do repositório (Fase 3, D-008).

.DESCRIPTION
  Roda, a partir da raiz:
    rexglue init --project-name genrex --xex-path ./assets/default.xex --project-root .
  com o rexglue.exe do BUILD do submódulo, para o init gravar
  REXSDK_DIR=${sourceDir}/third_party/rexglue-sdk nos presets (D-002).
  Depois:
  - liga o include config/functions.toml em [entrypoint].includes (funções que a
    análise não acha; mantido por scripts/codegen_errors.py --apply);
  - extrai as conquistas (rexglue init achievements) para assets/metadata, onde o
    runtime procura primeiro (folders-and-storage.md, "Metadata"). Derivado do
    jogo, por isso fica em assets/ (gitignored).
  Não sobrescreve nada: se CMakeLists.txt, CMakePresets.json ou o manifesto já
  existirem, para.
#>
[CmdletBinding()]
param(
    [switch] $NoAchievements
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\lib\common.ps1"
$Root = Get-GenRexRoot
Set-Location $Root
$LogDir = Get-GenRexLogDir 'init'
$stamp = Get-GenRexStamp

$xex = Join-Path $Root 'assets\default.xex'
if (-not (Test-Path -LiteralPath $xex)) { throw 'assets\default.xex não existe — rode scripts/prepare-assets.ps1 antes.' }
$exists = @('CMakeLists.txt', 'CMakePresets.json', 'genrex_manifest.toml') | Where-Object { Test-Path (Join-Path $Root $_) }
if ($exists) { throw "Projeto já iniciado ($($exists -join ', ')). Nada foi alterado." }

$rex = Get-RexglueExe   # build do submódulo (ver D-002)
Write-Host "rexglue: $rex"
$log = Join-Path $LogDir "init-$stamp.log"
& $rex --log-file $log init --project-name genrex --xex-path ./assets/default.xex --project-root . *>&1 |
    Tee-Object -FilePath "$log.console"
if ($LASTEXITCODE -ne 0) { throw "rexglue init falhou ($LASTEXITCODE) — ver $log" }

$presets = Get-Content -LiteralPath (Join-Path $Root 'CMakePresets.json') -Raw
if ($presets -notmatch '"REXSDK_DIR":\s*"\$\{sourceDir\}/third_party/rexglue-sdk"') {
    Write-Warning 'CMakePresets.json sem REXSDK_DIR=third_party/rexglue-sdk — o projeto usaria o SDK instalado (find_package), não o submódulo. Ver D-002.'
}

# Include das funções declaradas à mão/automaticamente.
$funcs = Join-Path $Root 'config\functions.toml'
if (-not (Test-Path -LiteralPath $funcs)) { throw 'config\functions.toml sumiu do repositório.' }
$manifestPath = Join-Path $Root 'genrex_manifest.toml'
$manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding utf8
$entry = [regex]::Match($manifest, '(?ms)^\[entrypoint\]\s*$.*?^includes\s*=\s*\[\s*\]')
if ($entry.Success) {
    $patched = $manifest.Substring(0, $entry.Index) +
        ($entry.Value -replace 'includes\s*=\s*\[\s*\]$', 'includes = ["config/functions.toml"]') +
        $manifest.Substring($entry.Index + $entry.Length)
    Set-Content -LiteralPath $manifestPath -Value $patched -Encoding utf8 -NoNewline
    Write-Host '[ok] [entrypoint].includes = ["config/functions.toml"]'
} else {
    Write-Warning 'Não achei "includes = []" em [entrypoint]; ligue config/functions.toml à mão.'
}

if (-not $NoAchievements) {
    $meta = Join-Path $Root 'assets\metadata'
    $alog = Join-Path $LogDir "achievements-$stamp.log"
    & $rex --log-file $alog init achievements ./assets/default.xex $meta *>&1 | Select-Object -Last 5
    if ($LASTEXITCODE -ne 0) { Write-Warning "init achievements falhou ($LASTEXITCODE) — o jogo roda sem; ver $alog" }
    else { Write-Host "[ok] conquistas em $meta" }
}

Write-Host "`nArquivos do projeto:"
Get-ChildItem -LiteralPath $Root -File | Where-Object { $_.Name -in 'CMakeLists.txt', 'CMakePresets.json', 'genrex_manifest.toml' } |
    ForEach-Object { "  $($_.Name)" }
Get-ChildItem -LiteralPath (Join-Path $Root 'src') -File | ForEach-Object { "  src/$($_.Name)" }
Write-Host "`nPróximo: pwsh scripts/codegen.ps1 -Apply  (análise) e depois scripts/build-game.ps1"
