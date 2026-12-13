# Rex-Recomp — autor: Jhowzxcv (https://github.com/Jhowzxcv)
<#
.SYNOPSIS
  Amostra a memória do genrex.exe em intervalos (teste de resistência) até ele fechar.
.PARAMETER Out       CSV de saída (t_s, working_set_mb, private_mb, handles, threads).
.PARAMETER Interval  Segundos entre amostras (padrão 30).
#>
[CmdletBinding()]
param([Parameter(Mandatory)] [string] $Out, [int] $Interval = 30, [int] $WaitStart = 60)
$t0 = Get-Date
$root = Split-Path -Parent $PSScriptRoot   # independe do nome da pasta do clone
$p = $null
for ($i = 0; $i -lt $WaitStart -and -not $p; $i++) { Start-Sleep 1; $p = Get-Process genrex -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$root\*" } | Select-Object -First 1 }
if (-not $p) { throw 'genrex.exe não apareceu' }
't_s,working_set_mb,private_mb,handles,threads' | Set-Content -LiteralPath $Out -Encoding utf8
while (-not $p.HasExited) {
    $p.Refresh()
    # Cultura invariante: em pt-BR o "F1" sai com vírgula decimal e embaralha o CSV.
    [string]::Format([cultureinfo]::InvariantCulture, '{0},{1:F1},{2:F1},{3},{4}', [int]((Get-Date) - $t0).TotalSeconds, ($p.WorkingSet64/1MB), ($p.PrivateMemorySize64/1MB), $p.HandleCount, $p.Threads.Count) |
        Add-Content -LiteralPath $Out -Encoding utf8
    Start-Sleep -Seconds $Interval
}
"processo encerrado (código $($p.ExitCode))" | Write-Host
