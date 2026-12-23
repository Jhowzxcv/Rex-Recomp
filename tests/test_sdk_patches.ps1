# Rex-Recomp — autor: Jhowzxcv (https://github.com/Jhowzxcv)
# Testes de scripts/lib/sdk-patches.ps1 com um "SDK" de mentira em pasta temporária.
#   pwsh -NoProfile -File tests/test_sdk_patches.ps1
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\..\scripts\lib\common.ps1"
. "$PSScriptRoot\..\scripts\lib\sdk-patches.ps1"
$env:GENREX_SDK_PATCHES = $null
$script:failed = 0
function Check([string] $Name, [bool] $Ok) {
    Write-Host ('{0} {1}' -f $(if ($Ok) { '[ok]   ' } else { '[FALHA]' }), $Name)
    if (-not $Ok) { $script:failed++ }
}
$tmp = Join-Path ([IO.Path]::GetTempPath()) "genrex-patches-$PID"
$sdk = Join-Path $tmp 'sdk'; $patches = Join-Path $tmp 'patches'
New-Item -ItemType Directory -Force -Path $sdk, $patches | Out-Null
function Read-Code { (Get-Content -LiteralPath (Join-Path $sdk 'a.txt')) -join ',' }
function Set-Code([string[]] $Lines) { [IO.File]::WriteAllText((Join-Path $sdk 'a.txt'), ($Lines -join "`n") + "`n") }
function New-TestPatch([string] $Name, [string[]] $From, [string[]] $To) {
    Set-Code $From; git -C $sdk add a.txt; Set-Code $To
    git -C $sdk diff --output="$(Join-Path $patches $Name)" -- a.txt
    git -C $sdk reset -q; git -C $sdk checkout -q -- a.txt
}
$sync = { Sync-GenRexSdkPatches -Sdk $sdk -PatchDir $patches 6>$null }
try {
    $base = 1..9 | ForEach-Object { "$_" }
    git -C $sdk init -q; git -C $sdk config core.autocrlf false
    git -C $sdk config user.name teste; git -C $sdk config user.email teste@example.invalid
    Set-Code $base; git -C $sdk add a.txt; git -C $sdk commit -q -m base
    $one = @('1', 'um') + $base[2..8]; $two = $one[0..1] + @('tres') + $one[3..8]   # linhas vizinhas

    New-TestPatch '0001-a.patch' $base $one
    & $sync; Check 'aplica no SDK limpo' ((Read-Code) -eq ($one -join ','))
    $time = (Get-Item (Join-Path $sdk 'a.txt')).LastWriteTimeUtc
    & $sync; Check 'repetir não reescreve os arquivos' ((Get-Item (Join-Path $sdk 'a.txt')).LastWriteTimeUtc -eq $time)

    git -C $sdk checkout -q -- a.txt
    & $sync; Check 'reaplica depois de um checkout' ((Read-Code) -eq ($one -join ','))

    New-TestPatch '0002-b.patch' $one $two
    Set-Code $one   # estado de quem atualiza: só o primeiro patch aplicado
    & $sync; Check 'acrescenta um patch novo sobre o antigo' ((Read-Code) -eq ($two -join ','))
    & $sync; Check 'dois patches no mesmo arquivo: repetir não muda' ((Read-Code) -eq ($two -join ','))

    $new = Join-Path $sdk 'novo.txt'
    [IO.File]::WriteAllText($new, "novo`n"); git -C $sdk add -N novo.txt
    git -C $sdk diff --output="$(Join-Path $patches '0003-c.patch')" -- novo.txt
    git -C $sdk reset -q; Remove-Item $new
    & $sync; Check 'patch que cria um arquivo' ((Test-Path $new) -and (Read-Code) -eq ($two -join ','))
    git -C $sdk add novo.txt; [IO.File]::WriteAllText($new, "novo`nmudado`n")
    git -C $sdk diff --output="$(Join-Path $patches '0004-d.patch')" -- novo.txt
    git -C $sdk reset -q; [IO.File]::WriteAllText($new, "novo`n")
    & $sync; Check 'outro patch muda o arquivo criado' ((Get-Content $new) -join ',' -eq 'novo,mudado')
    Set-Content (Join-Path $patches '0005-e.patch') (Get-Content (Join-Path $patches '0003-c.patch') -Raw).Replace('novo.txt', 'outro.txt') -NoNewline
    $threw = $false; try { & $sync } catch { $threw = $true }
    Check 'mais um patch depois disso ainda entra' (-not $threw -and (Test-Path (Join-Path $sdk 'outro.txt')) -and (Get-Content $new) -join ',' -eq 'novo,mudado')
    Remove-Item (Join-Path $patches '0004-d.patch'), (Join-Path $patches '0005-e.patch')
    & $sync; Check 'retirados, sobra o arquivo como foi criado' ((Get-Content $new) -join ',' -eq 'novo' -and -not (Test-Path (Join-Path $sdk 'outro.txt')))
    Remove-Item (Join-Path $patches '0003-c.patch')
    & $sync; Check 'retirado, o arquivo criado sai' (-not (Test-Path $new) -and (Read-Code) -eq ($two -join ','))

    Remove-Item (Join-Path $patches '0002-b.patch')
    & $sync; Check 'patch retirado é desfeito' ((Read-Code) -eq ($one -join ','))

    $other = @('1', 'dois') + $base[2..8]
    New-TestPatch '0001-a.patch' $base $other
    Set-Code $one
    & $sync; Check 'patch alterado troca o antigo pelo novo' ((Read-Code) -eq ($other -join ','))

    New-TestPatch '0001-a.patch' $base $one
    Set-Code $one
    & $sync; Check 'patch refeito a partir do próprio SDK: reconhece' ((Read-Code) -eq ($one -join ','))

    $mine = @('1', 'meu') + $base[2..8]
    Set-Code $mine
    $threw = $false; try { & $sync } catch { $threw = $_.Exception.Message -match 'mudanças locais' }
    Check 'mudança local em conflito: para com aviso' $threw
    Check 'mudança local em conflito: não é apagada' ((Read-Code) -eq ($mine -join ','))

    $env:GENREX_SDK_PATCHES = 'manual'; & $sync; $env:GENREX_SDK_PATCHES = $null
    Check 'modo manual não toca no SDK' ((Read-Code) -eq ($mine -join ','))

    $plain = Join-Path $sdk 'sub'; New-Item -ItemType Directory -Path $plain | Out-Null
    $threw = $false; try { Sync-GenRexSdkPatches -Sdk $plain -PatchDir $patches 6>$null } catch { $threw = $_.Exception.Message -match 'submodule update' }
    Check 'pasta que não é o clone do SDK: recusa' $threw
} finally {
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
if ($script:failed) { Write-Host "$script:failed falha(s)"; exit 1 }
Write-Host 'todos passaram'; exit 0
