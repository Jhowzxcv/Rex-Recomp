# Rex-Recomp — autor: Jhowzxcv (https://github.com/Jhowzxcv)
# ConvertTo-GenRexIcon com uma imagem sintética (nenhum arquivo do jogo): o .ico
# tem os 7 tamanhos, entradas PNG e o Windows consegue abri-lo.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\..\scripts\lib\common.ps1"
Add-Type -AssemblyName System.Drawing
$dir = Join-Path ([IO.Path]::GetTempPath()) ("genrex-icon-" + [guid]::NewGuid())
New-Item -ItemType Directory -Path $dir | Out-Null
$fail = 0
function Check([bool] $ok, [string] $what) { if (-not $ok) { Write-Host "[FALHA] $what" -ForegroundColor Red; $script:fail++ } }
try {
    $png = Join-Path $dir 'title.png'
    $bmp = [System.Drawing.Bitmap]::new(64, 64)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.Clear([System.Drawing.Color]::DarkOrange)
    $g.FillEllipse([System.Drawing.Brushes]::SteelBlue, 8, 8, 48, 48)
    $g.Dispose(); $bmp.Save($png, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()

    $ico = Join-Path $dir 'icon.ico'
    ConvertTo-GenRexIcon -Png $png -Ico $ico
    $b = [IO.File]::ReadAllBytes($ico)
    Check ([BitConverter]::ToUInt16($b, 0) -eq 0 -and [BitConverter]::ToUInt16($b, 2) -eq 1) 'cabeçalho ICONDIR'
    $count = [BitConverter]::ToUInt16($b, 4)
    Check ($count -eq 7) "7 imagens (veio $count)"
    $expected = 16, 24, 32, 48, 64, 128, 0   # 0 = 256
    for ($i = 0; $i -lt [Math]::Min($count, 7); $i++) {
        $e = 6 + 16 * $i
        Check ($b[$e] -eq $expected[$i] -and $b[$e + 1] -eq $expected[$i]) "tamanho da entrada $i"
        $off = [BitConverter]::ToUInt32($b, $e + 12)
        Check ($b[$off] -eq 0x89 -and $b[$off + 1] -eq 0x50 -and $b[$off + 2] -eq 0x4E -and $b[$off + 3] -eq 0x47) "entrada $i é PNG"
    }
    $icon = [System.Drawing.Icon]::new($ico, 32, 32)
    Check ($icon.Width -eq 32) 'o Windows abre o ícone'
    $icon.Dispose()
} finally {
    Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue
}
if ($fail) { exit 1 }
Write-Host '[ok] ícone (.ico com 7 tamanhos)'
exit 0
