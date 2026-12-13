<#
  Teste de integração do scripts/prepare-assets.ps1 com ISOs SINTÉTICAS
  (tests/synthetic.py) e o `rexglue vfs dump` real do SDK. Nenhum dado do jogo.

  Casos:
    1. ISO com Title ID 415608AD       -> saída 0, default.xex e media/ extraídos, bytes iguais
    2. ISO com outro Title ID          -> saída 2 (não é o jogo esperado)
    3. Destino já com arquivos          -> saída 1 e nada sobrescrito
    4. Pasta já extraída (com default.xex) -> saída 0 via cópia

  Rodar: pwsh -NoProfile -File tests/test_prepare_assets.ps1
#>
$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$work = Join-Path ([IO.Path]::GetTempPath()) "genrex-test-prepare-$(Get-Random)"
New-Item -ItemType Directory -Path $work | Out-Null
$env:GENREX_LOG_ROOT = Join-Path $work 'logs'   # logs do teste não vão para logs/ do repo
$fail = 0
function Check([string] $name, [bool] $ok, [string] $detail = '') {
    if ($ok) { Write-Host "[ok]   $name" -ForegroundColor Green }
    else { Write-Host "[FAIL] $name $detail" -ForegroundColor Red; $script:fail++ }
}
function Invoke-Prepare([string[]] $prepArgs) {
    $out = & pwsh -NoProfile -File (Join-Path $Root 'scripts\prepare-assets.ps1') @prepArgs 2>&1
    [pscustomobject]@{ Code = $LASTEXITCODE; Out = ($out -join "`n") }
}

try {
    $isoOk = Join-Path $work 'ok.iso'
    $isoBad = Join-Path $work 'outro.iso'
    py -3.13 -I (Join-Path $Root 'tests\synthetic.py') $isoOk --title-id 415608AD | Out-Null
    py -3.13 -I (Join-Path $Root 'tests\synthetic.py') $isoBad --title-id 41560999 | Out-Null

    # 1
    $d1 = Join-Path $work 'd1'
    $r = Invoke-Prepare @('-Source', $isoOk, '-Dest', $d1)
    Check 'ISO correta -> 0' ($r.Code -eq 0) "(saída $($r.Code))`n$($r.Out)"
    Check 'default.xex extraído' (Test-Path (Join-Path $d1 'default.xex'))
    Check 'media/readme.txt extraído' (Test-Path (Join-Path $d1 'media\readme.txt'))
    $big = Join-Path $d1 'media\big.bin'
    $expected = [byte[]] (0..255) * 20
    Check 'media/big.bin com bytes corretos' ((Test-Path $big) -and
        ([Convert]::ToBase64String([IO.File]::ReadAllBytes($big)) -eq [Convert]::ToBase64String($expected)))
    Check 'Title ID no relatório' ($r.Out -match 'Title ID: 415608AD')

    # 2
    $d2 = Join-Path $work 'd2'
    $r = Invoke-Prepare @('-Source', $isoBad, '-Dest', $d2)
    Check 'Title ID errado -> 2' ($r.Code -eq 2) "(saída $($r.Code))"

    # 3
    $d3 = Join-Path $work 'd3'
    New-Item -ItemType Directory -Path $d3 | Out-Null
    Set-Content -LiteralPath (Join-Path $d3 'meu.txt') -Value 'nao apagar'
    $r = Invoke-Prepare @('-Source', $isoOk, '-Dest', $d3)
    Check 'destino ocupado -> 1' ($r.Code -eq 1) "(saída $($r.Code))"
    Check 'arquivo existente intacto' ((Get-Content (Join-Path $d3 'meu.txt')) -eq 'nao apagar')
    Check 'nada extraído no destino ocupado' (-not (Test-Path (Join-Path $d3 'default.xex')))

    # 4
    $d4 = Join-Path $work 'd4'
    $r = Invoke-Prepare @('-Source', $d1, '-Dest', $d4)
    Check 'pasta extraída -> 0' ($r.Code -eq 0) "(saída $($r.Code))`n$($r.Out)"
    Check 'cópia tem media/big.bin' (Test-Path (Join-Path $d4 'media\big.bin'))
} finally {
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}

if ($fail) { Write-Host "`n$fail falha(s)" -ForegroundColor Red; exit 1 }
Write-Host "`ntodos os casos passaram" -ForegroundColor Green
exit 0
