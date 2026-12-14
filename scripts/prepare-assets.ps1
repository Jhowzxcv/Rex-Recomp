<#
.SYNOPSIS
  Prepara assets/ a partir da cópia do jogo JÁ VARRIDA por scan-game-archive.ps1.

.DESCRIPTION
  Aceita uma imagem de disco (ISO/XISO) ou uma pasta.
  - Imagem: inspect_game.py (GDFX + hashes + comparação com o Redump), depois
    `rexglue vfs dump <imagem> <Dest>` — o extrator GDFX do próprio SDK.
  - Pasta com default.xex: copia como está (robocopy, sem atributos/ACL).
  - Pasta com uma única imagem dentro: trata como imagem.
  Depois confere default.xex (XEX2, Title ID 415608AD) e grava o inventário de
  arquivos (tamanho + hashes) e o resumo por extensão em logs/assets/.
  Nada vai para o Git: assets/ é gitignored (só o README.md é versionado).

.PARAMETER Source  ISO/XISO ou pasta extraída pelo scan (ex.: C:\GenRexGame\extract).
.PARAMETER Dest    Pasta de destino (padrão: <repo>\assets). Precisa estar vazia,
                   exceto o README.md.
.PARAMETER ExpectTitleId  Title ID esperado (padrão 415608AD). Use '' para não exigir
                   (só no teste com a ISO de exemplo do SDK).
.PARAMETER SkipImageHash  Não calcula os hashes da imagem (o scan já pode ter feito).
.PARAMETER NoMetadata  Não extrai conquistas e ícone do jogo (rexglue init achievements)
                       para <Dest>\metadata.

  Saída: 0 = pronto; 1 = erro; 2 = arquivo não é o jogo esperado.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Source,
    [string] $Dest,
    [string] $ExpectTitleId = '415608AD',
    [switch] $SkipImageHash,
    [switch] $NoMetadata
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\lib\common.ps1"
$Root = Get-GenRexRoot
if (-not $Dest) { $Dest = Join-Path $Root 'assets' }
# Absoluto desde já: o inventário recorta caminhos pelo comprimento de $Dest.
$Dest = [IO.Path]::GetFullPath($Dest, (Get-Location).Path)
$LogDir = Get-GenRexLogDir 'assets'
$stamp = Get-GenRexStamp
$report = [ordered]@{ started = (Get-Date).ToString('s'); source = $Source; dest = $Dest }

function Write-Step([string] $m) { Write-Host "`n== $m" }

$src = Get-Item -LiteralPath $Source
$image = $null
$folder = $null
if ($src.PSIsContainer) {
    $xex = Get-ChildItem -LiteralPath $src.FullName -Recurse -File |
        Where-Object { $_.Name -ieq 'default.xex' } | Select-Object -First 1
    if ($xex) {
        $folder = $xex.Directory.FullName
    } else {
        $imgs = @(Get-ChildItem -LiteralPath $src.FullName -Recurse -File |
            Where-Object { $_.Extension -in '.iso', '.xiso' })
        if ($imgs.Count -ne 1) {
            throw "Em $($src.FullName): sem default.xex e com $($imgs.Count) imagem(ns) de disco — indique o arquivo."
        }
        $image = $imgs[0].FullName
    }
} else {
    $image = $src.FullName
}

# Destino: vazio, exceto o README.md versionado.
New-Item -ItemType Directory -Force -Path $Dest | Out-Null
$existing = @(Get-ChildItem -LiteralPath $Dest -Force | Where-Object { $_.Name -ne 'README.md' })
if ($existing.Count) {
    throw "$Dest já tem $($existing.Count) item(ns) (ex.: $($existing[0].Name)). Esvazie antes — não sobrescrevo arquivos do jogo."
}

if ($image) {
    $size = (Get-Item -LiteralPath $image).Length
    $needGB = [Math]::Ceiling($size / 1GB) + 2
    $free = Get-FreeGB $Dest
    Write-Host "imagem: $image ($([Math]::Round($size/1GB,2)) GB); livre no destino: $free GB"
    if ($free -lt $needGB) { throw "Espaço insuficiente: precisa de ~$needGB GB livres, há $free GB." }

    Write-Step 'Inspeção da imagem (GDFX, hashes, Redump)'
    $isoJson = Join-Path $LogDir "inspect-image-$stamp.json"
    $isoInfo = Invoke-InspectGame -Target $image -JsonOut $isoJson -NoHash:$SkipImageHash
    $gdfx = $isoInfo.disc_image.gdfx
    if (-not $gdfx) { throw 'Assinatura GDFX ("MICROSOFT*XBOX*MEDIA") não encontrada — não é imagem de disco do Xbox 360.' }
    Write-Host "GDFX: partição $($gdfx.partition_offset) ($($gdfx.layout))"
    if ($isoInfo.disc_image.redump) { Write-Host "Redump: $($isoInfo.disc_image.redump.verdict)" }
    $report.image = [ordered]@{ path = $image; size = $size; inspect_json = $isoJson
                                gdfx = $gdfx; redump = $isoInfo.disc_image.redump }

    Write-Step "rexglue vfs dump -> $Dest"
    $rex = Get-RexglueExe -PreferInstall
    $dumpLog = Join-Path $LogDir "vfs-dump-$stamp.log"
    $t0 = Get-Date
    & $rex --log-file $dumpLog vfs dump $image $Dest *>&1 | Tee-Object -FilePath "$dumpLog.console" | Select-Object -Last 8
    if ($LASTEXITCODE -ne 0) { throw "vfs dump falhou ($LASTEXITCODE) — ver $dumpLog" }
    Write-Host ("[ok] extraído em {0:N1} min" -f ((Get-Date) - $t0).TotalMinutes)
    $report.vfs_dump_log = $dumpLog
} else {
    Write-Step "Copiando pasta $folder -> $Dest"
    # /E subpastas, /COPY:D só dados (sem atributos/ACL/ADS), /DCOPY:D, sem retentativas longas.
    robocopy $folder $Dest /E /COPY:D /DCOPY:D /R:1 /W:1 /NP /NFL /NDL /XJ | Select-Object -Last 12
    if ($LASTEXITCODE -ge 8) { throw "robocopy falhou ($LASTEXITCODE)" }
    $global:LASTEXITCODE = 0
    $report.copied_from = $folder
}

Write-Step 'Conferência do default.xex'
$xexFile = Get-ChildItem -LiteralPath $Dest -File | Where-Object { $_.Name -ieq 'default.xex' } | Select-Object -First 1
if (-not $xexFile) { throw "default.xex não está na raiz de $Dest — a imagem não é a de um jogo ou tem outro layout." }
if ($xexFile.Name -cne 'default.xex') {
    # O projeto (D-008) usa ./assets/default.xex; o VFS do SDK não diferencia caixa.
    Write-Host "renomeando $($xexFile.Name) -> default.xex"
    Rename-Item -LiteralPath $xexFile.FullName -NewName 'default.xex.tmp'
    Rename-Item -LiteralPath (Join-Path $Dest 'default.xex.tmp') -NewName 'default.xex'
    $xexFile = Get-Item -LiteralPath (Join-Path $Dest 'default.xex')
}
$xexJson = Join-Path $LogDir "inspect-xex-$stamp.json"
$xexInfo = (Invoke-InspectGame -Target $xexFile.FullName -JsonOut $xexJson).xex[0]
$exec = $xexInfo.execution_info
$titleId = if ($exec) { $exec.title_id } else { $null }
Write-Host "Title ID: $titleId  Media ID: $($exec.media_id)  versão: $($exec.version)  disco: $($exec.disc_number)/$($exec.disc_count)"
Write-Host "entry point: $($xexInfo.entry_point)  base: $($xexInfo.image_base_address)  formato: $($xexInfo.file_format.encryption)/$($xexInfo.file_format.compression)"
$report.xex = [ordered]@{ inspect_json = $xexJson; title_id = $titleId; media_id = $exec.media_id
                          version = $exec.version; sha256 = $xexInfo.hashes.sha256 }

Write-Step 'Inventário dos arquivos'
$files = Get-ChildItem -LiteralPath $Dest -Recurse -File | Where-Object { $_.FullName -ne (Join-Path $Dest 'README.md') }
$csv = Join-Path $LogDir "files-$stamp.csv"
$files | ForEach-Object {
    [pscustomobject]@{
        path   = [IO.Path]::GetRelativePath($Dest, $_.FullName).Replace('\', '/')
        size   = $_.Length
        sha256 = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
    }
} | Export-Csv -LiteralPath $csv -Encoding utf8
$byExt = $files | Group-Object { if ($_.Extension) { $_.Extension.ToLowerInvariant() } else { '(sem)' } } |
    Sort-Object { ($_.Group | Measure-Object Length -Sum).Sum } -Descending |
    Select-Object @{n='ext';e={$_.Name}}, Count, @{n='MB';e={[Math]::Round((($_.Group | Measure-Object Length -Sum).Sum)/1MB,1)}}
$byExt | Format-Table -AutoSize | Out-String | Write-Host
$total = ($files | Measure-Object Length -Sum).Sum
Write-Host ("{0} arquivos, {1:N2} GB; inventário: {2}" -f $files.Count, ($total/1GB), $csv)
$report.files = [ordered]@{ count = $files.Count; bytes = $total; inventory_csv = $csv; by_extension = $byExt }
$report.free_gb_after = Get-FreeGB $Dest

$verdict = 0
if ($ExpectTitleId -and $titleId -ne $ExpectTitleId) {
    Write-Host "`n[REPROVADO] Title ID $titleId difere do esperado $ExpectTitleId." -ForegroundColor Red
    $verdict = 2
} else {
    if (-not $NoMetadata) {
        # Conquistas e ícone do jogo para o runtime, o launcher e o atalho (package-dist).
        Write-Step 'Conquistas e ícone do jogo'
        $report.metadata = Invoke-GenRexMetadata -Xex $xexFile.FullName -Dest (Join-Path $Dest 'metadata') -LogDir $LogDir
    }
    Write-Host "`n[PRONTO] $Dest preparado." -ForegroundColor Green
}
$report.verdict = $verdict
$summary = Join-Path $LogDir "prepare-$stamp.json"
$report | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $summary -Encoding utf8
Write-Host "resumo: $summary"
exit $verdict
