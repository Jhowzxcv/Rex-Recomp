<#
.SYNOPSIS
  Compila e roda os testes C++ próprios (tests/cpp/test_*.cpp) com o Clang do VS.
  Cada arquivo vira um executável em out/tests/; código 0 = todos passaram.
#>
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\..\scripts\lib\common.ps1"
$Root = Get-GenRexRoot
$null = Enter-GenRexDevShell -Jobs 1
$out = Join-Path $Root 'out\tests'
New-Item -ItemType Directory -Force -Path $out | Out-Null
# O src do SDK é para os cabeçalhos que as correções do projeto acrescentam (patches/rexglue-sdk).
$inc = @("-I$Root\src", "-I$Root\third_party\rexglue-sdk\include", "-I$Root\third_party\rexglue-sdk\src")
$fail = 0
foreach ($t in Get-ChildItem (Join-Path $PSScriptRoot 'cpp') -Filter 'test_*.cpp') {
    $exe = Join-Path $out ($t.BaseName + '.exe')
    & clang++ -std=c++23 -O1 -Wall -Wextra -Werror @inc $t.FullName -o $exe
    if ($LASTEXITCODE -ne 0) { Write-Host "[FALHA] compilação de $($t.Name)" -ForegroundColor Red; $fail++; continue }
    & $exe
    if ($LASTEXITCODE -ne 0) { Write-Host "[FALHA] $($t.Name)" -ForegroundColor Red; $fail++ }
}
if ($fail) { exit 1 }
Write-Host '[ok] testes C++' -ForegroundColor Green
exit 0
