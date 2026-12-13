# Generator Rex Recompiled — autor: Jhowzxcv (https://github.com/Jhowzxcv)
# Ida e volta do escape de argumentos (Join-WinArguments): o Python no Windows lê o
# argv pelas regras do CRT, as mesmas do genrex.exe e do Xenia.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\..\scripts\lib\common.ps1"
$cases = @('simples', 'com espaço', 'C:\Meus saves\', 'C:\x\y', 'aspa"dentro', 'barra\"aspa', '', '--title.game_root=C:\a b\c\', 'fim\\')
$line = Join-WinArguments $cases
$psi = [Diagnostics.ProcessStartInfo]::new('py', "-3.13 -I -c ""import sys,json;print(json.dumps(sys.argv[1:]))"" $line")
$psi.RedirectStandardOutput = $true; $psi.UseShellExecute = $false
$p = [Diagnostics.Process]::Start($psi); $out = $p.StandardOutput.ReadToEnd(); $p.WaitForExit()
$got = $out | ConvertFrom-Json
$fail = 0
for ($i = 0; $i -lt $cases.Count; $i++) {
    if ($got[$i] -cne $cases[$i]) { Write-Host "[FALHA] '$($cases[$i])' -> '$($got[$i])'" -ForegroundColor Red; $fail++ }
}
if ($got.Count -ne $cases.Count) { Write-Host "[FALHA] $($got.Count) argumentos, esperado $($cases.Count)" -ForegroundColor Red; $fail++ }
if ($fail) { exit 1 }
Write-Host "[ok] escape de argumentos ($($cases.Count) casos)"
exit 0
