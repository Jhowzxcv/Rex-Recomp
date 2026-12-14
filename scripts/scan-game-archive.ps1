<#
.SYNOPSIS
  Varre e extrai com segurança um pacote do jogo (RAR/7z/ZIP, com ou sem senha)
  antes de ele entrar no projeto.

.DESCRIPTION
  Camadas, na ordem (para na primeira falha grave):
    1. Windows Defender no pacote fechado.
    2. Listagem do conteúdo: caminhos perigosos (.., absolutos), links,
       atributos oculto/sistema, extensões executáveis, extensão dupla.
    3. Teste de integridade (CRC) do pacote.
    4. Extração para uma pasta NOVA e vazia (dados não confiáveis isolados).
    5. Pós-extração: assinatura (magic) de cada arquivo — PE "MZ", atalho LNK,
       scripts —, reparse points e fluxos alternativos (ADS).
    6. Windows Defender na pasta extraída + ameaças registradas desde o início.
  O relatório vai para logs/scan/ (gitignored). Nada é executado do pacote.

.PARAMETER Archive   Pacote a verificar.
.PARAMETER Password  Senha de extração, se houver (não é gravada no relatório).
.PARAMETER OutDir    Pasta de extração (padrão: game\extracted); precisa não existir ou estar vazia.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Archive,
    [string] $Password,
    [string] $OutDir
)

$ErrorActionPreference = 'Stop'
$Root   = Split-Path -Parent $PSScriptRoot
if (-not $OutDir) { $OutDir = Join-Path $Root 'game\extracted' }   # o setup procura o jogo em game/
$SevenZ = Join-Path $Root 'tools\7zip\7z.exe'
$Mp     = Join-Path $env:ProgramFiles 'Windows Defender\MpCmdRun.exe'
$Start  = Get-Date
$LogDir = Join-Path $Root 'logs\scan'
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null
$Report = Join-Path $LogDir ("scan-{0:yyyyMMdd-HHmmss}.md" -f $Start)

$Fail = $false
$Warn = [System.Collections.Generic.List[string]]::new()
function Log([string] $s) { Write-Host $s; Add-Content -Path $Report -Value $s -Encoding utf8 }
function Stop-Scan([string] $why) { Log "`n**REPROVADO:** $why"; exit 2 }

if (-not (Test-Path -LiteralPath $Archive)) { throw "Pacote não encontrado: $Archive" }
if (-not (Test-Path $SevenZ)) { throw "7-Zip ausente: rode scripts/setup-toolchain.ps1 -Only 7zr,7zip" }
if (-not (Test-Path $Mp)) { throw "MpCmdRun.exe não encontrado em $Mp" }
# "-p" sozinho faria o 7-Zip pedir a senha no console; sem senha, passa uma
# qualquer (ignorada em pacote sem cifra, e falha rápido em pacote cifrado).
[string[]] $pw = if ($Password) { "-p$Password" } else { '-pSEM_SENHA' }

$arc = Get-Item -LiteralPath $Archive
Log "# Varredura do pacote do jogo — $($Start.ToString('yyyy-MM-dd HH:mm:ss'))"
Log ""
Log "- Pacote: ``$($arc.FullName)`` ($('{0:N0}' -f $arc.Length) bytes)"
Log "- SHA-256 do pacote: ``$((Get-FileHash -Algorithm SHA256 -LiteralPath $arc.FullName).Hash.ToLower())``"
$mps = Get-MpComputerStatus
Log "- Defender: antivírus $($mps.AntivirusEnabled), tempo real $($mps.RealTimeProtectionEnabled), assinaturas $($mps.AntivirusSignatureVersion) de $($mps.AntivirusSignatureLastUpdated)"

# 1. Defender no pacote fechado
Log "`n## 1. Defender no pacote"
$out = & $Mp -Scan -ScanType 3 -File $arc.FullName 2>&1 | Out-String
$code = $LASTEXITCODE
Log ('```' + "`n" + $out.Trim() + "`n" + '```')
if ($code -ne 0) { Stop-Scan "Defender devolveu código $code no pacote." }

# 2. Listagem
Log "`n## 2. Conteúdo do pacote"
$slt = & $SevenZ l -slt @pw $arc.FullName 2>&1
if ($LASTEXITCODE -ne 0) { Log ('```' + "`n" + ($slt | Out-String).Trim() + "`n" + '```'); Stop-Scan "7-Zip não conseguiu listar (senha errada ou pacote corrompido)." }
$entries = @(); $cur = $null
foreach ($line in $slt) {
    if ($line -match '^Path = (.*)$') { if ($cur) { $entries += [pscustomobject]$cur }; $cur = @{ Path = $Matches[1] } }
    elseif ($cur -and $line -match '^(Size|Attributes|Encrypted|Folder|Symbolic Link|Hard Link|Method) = (.*)$') { $cur[$Matches[1]] = $Matches[2] }
}
if ($cur) { $entries += [pscustomobject]$cur }
$entries = @($entries | Where-Object { $_.Path -and $_.Path -ne $arc.FullName })
$badExt = 'exe','dll','scr','com','bat','cmd','ps1','psm1','vbs','vbe','js','jse','wsf','wsh','hta','lnk','msi','msp','reg','jar','url','pif','cpl','sys','inf','scf','chm'
Log "| Caminho | Tamanho | Atributos | Cifrado |"
Log "|---|---:|---|---|"
foreach ($e in $entries) {
    Log "| $($e.Path) | $($e.Size) | $($e.Attributes) | $($e.Encrypted) |"
    $p = $e.Path
    if ($p -match '(^|[\\/])\.\.([\\/]|$)' -or $p -match '^[A-Za-z]:' -or $p -match '^[\\/]') { $Fail = $true; $Warn.Add("caminho perigoso: $p") }
    if ($e.'Symbolic Link' -or $e.'Hard Link') { $Fail = $true; $Warn.Add("link dentro do pacote: $p") }
    if ($e.Attributes -match '\bH\b|\bS\b|^[^ ]*[HS]') { $Warn.Add("atributo oculto/sistema: $p ($($e.Attributes))") }
    $ext = [IO.Path]::GetExtension($p).TrimStart('.').ToLower()
    if ($badExt -contains $ext) { $Warn.Add("extensão executável/script: $p") }
    if ([IO.Path]::GetFileName($p) -match '\.[A-Za-z0-9]{2,4}\.(exe|scr|com|bat|cmd|js|vbs|lnk)$') { $Fail = $true; $Warn.Add("extensão dupla: $p") }
}
if ($Fail) { Log "`nAlertas:"; $Warn | ForEach-Object { Log "- $_" }; Stop-Scan "pacote com caminho perigoso, link ou extensão dupla." }

# 3. Integridade
Log "`n## 3. Teste de integridade"
$t = & $SevenZ t @pw $arc.FullName 2>&1 | Select-Object -Last 6 | Out-String
$tcode = $LASTEXITCODE
Log ('```' + "`n" + $t.Trim() + "`n" + '```')
if ($tcode -ne 0) { Stop-Scan "teste de integridade falhou (código $tcode)." }

# 4. Extração isolada
Log "`n## 4. Extração"
if ((Test-Path $OutDir) -and (Get-ChildItem -Force $OutDir | Select-Object -First 1)) { Stop-Scan "a pasta $OutDir já tem conteúdo; use uma pasta nova." }
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$x = & $SevenZ x @pw "-o$OutDir" -y $arc.FullName 2>&1 | Select-Object -Last 6 | Out-String
$xcode = $LASTEXITCODE
Log ('```' + "`n" + $x.Trim() + "`n" + '```')
if ($xcode -ne 0) { Stop-Scan "extração falhou (código $xcode)." }

# 5. Pós-extração: assinatura real de cada arquivo
Log "`n## 5. Arquivos extraídos (assinatura real)"
function Get-Magic([string] $path) {
    $fs = [IO.File]::OpenRead($path)
    try { $buf = New-Object byte[] 16; $n = $fs.Read($buf, 0, 16) } finally { $fs.Dispose() }
    $b = $buf[0..([Math]::Max(0, $n - 1))]
    $ascii = -join ($b | ForEach-Object { if ($_ -ge 32 -and $_ -lt 127) { [char]$_ } else { '.' } })
    if ($n -ge 2 -and $b[0] -eq 0x4D -and $b[1] -eq 0x5A) { return 'PE/MZ (executável Windows)' }
    if ($n -ge 4 -and $b[0] -eq 0x4C -and $b[1] -eq 0 -and $b[2] -eq 0 -and $b[3] -eq 0) { return 'LNK (atalho)' }
    if ($ascii.StartsWith('XEX2')) { return 'XEX2 (Xbox 360)' }
    if ($ascii.StartsWith('CON ') -or $ascii.StartsWith('LIVE') -or $ascii.StartsWith('PIRS')) { return "STFS ($($ascii.Substring(0,4)))" }
    if ($ascii.StartsWith('Rar!') -or $ascii.StartsWith('7z') -or $ascii.StartsWith('PK')) { return "pacote ($($ascii.Substring(0,4)))" }
    if ($ascii -match '^(#!|@echo|<script|<html)' ) { return "script/texto ($ascii)" }
    return "outro ($ascii)"
}
Log "| Arquivo | Tamanho | Assinatura |"
Log "|---|---:|---|"
$files = @(Get-ChildItem -LiteralPath $OutDir -Recurse -Force)
foreach ($f in $files) {
    if ($f.Attributes -band [IO.FileAttributes]::ReparsePoint) { $Fail = $true; $Warn.Add("reparse point/link: $($f.FullName)") }
    if ($f.PSIsContainer) { continue }
    $rel = $f.FullName.Substring($OutDir.Length).TrimStart('\')
    $m = Get-Magic $f.FullName
    Log "| $rel | $('{0:N0}' -f $f.Length) | $m |"
    if ($m -like 'PE/MZ*' -or $m -like 'LNK*') { $Fail = $true; $Warn.Add("executável/atalho Windows extraído: $rel") }
    if ($m -like 'script*') { $Warn.Add("script extraído: $rel") }
    $ads = @(Get-Item -LiteralPath $f.FullName -Stream * -ErrorAction SilentlyContinue | Where-Object { $_.Stream -notin ':$DATA', 'Zone.Identifier' })
    foreach ($s in $ads) { $Warn.Add("fluxo alternativo (ADS) '$($s.Stream)' em $rel") }
}

# 6. Defender na pasta extraída + ameaças desde o início
Log "`n## 6. Defender na pasta extraída"
$out = & $Mp -Scan -ScanType 3 -File $OutDir 2>&1 | Out-String
$code2 = $LASTEXITCODE
Log ('```' + "`n" + $out.Trim() + "`n" + '```')
$threats = @(Get-MpThreatDetection -ErrorAction SilentlyContinue | Where-Object { $_.InitialDetectionTime -ge $Start.AddMinutes(-1) })
if ($threats.Count) {
    $Fail = $true
    foreach ($th in $threats) { $Warn.Add("Defender detectou ThreatID $($th.ThreatID) em $($th.Resources -join ', ')") }
}
if ($code2 -ne 0) { $Fail = $true; $Warn.Add("Defender devolveu código $code2 na pasta extraída") }

Log "`n## Resultado"
if ($Warn.Count) { $Warn | ForEach-Object { Log "- $_" } } else { Log "- nenhum alerta" }
if ($Fail) { Stop-Scan "ver alertas acima. Não usar estes arquivos." }
Log "`n**APROVADO** — $($files.Count) itens em $OutDir. Relatório: $Report"
exit 0
