<#
.SYNOPSIS
  Instala o Visual Studio 2026 Build Tools com o que o ReXGlue v0.14.0 exige
  no Windows: MSVC (STL/CRT), Windows SDK e o Clang do Visual Studio.

.DESCRIPTION
  Este script é para o PROPRIETÁRIO rodar: o instalador da Microsoft pede
  elevação (UAC) e a aceitação da licença do Visual Studio, e essas duas
  decisões são dele.

  - Baixa o bootstrapper oficial de https://aka.ms/vs/18/stable/vs_buildtools.exe
  - Confere a assinatura Authenticode (tem de ser da Microsoft Corporation)
  - Abre o instalador com as cargas já marcadas (não é silencioso: a tela de
    instalação e a licença aparecem para você confirmar)

  Depois de instalar, rode scripts/check-env.ps1. Se o Clang do VS for menor que
  22, o projeto usa o LLVM oficial portátil (scripts/setup-toolchain.ps1 -Only llvm).
#>
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$Url  = 'https://aka.ms/vs/18/stable/vs_buildtools.exe'
$Dest = Join-Path $env:TEMP 'vs_buildtools_2026.exe'

Write-Host "Baixando o bootstrapper oficial: $Url"
Invoke-WebRequest -Uri $Url -OutFile $Dest -UseBasicParsing

$sig = Get-AuthenticodeSignature $Dest
if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'O=Microsoft Corporation') {
    Remove-Item -Force $Dest
    throw "Assinatura inválida ou não é da Microsoft: $($sig.Status) / $($sig.SignerCertificate.Subject)"
}
Write-Host "Assinatura OK: $($sig.SignerCertificate.Subject)"

# Sem --norestart: ele exige --quiet ou --passive (o setup.exe sai com 87 se
# vier sozinho), e aqui o instalador é interativo de propósito.
$vsArgs = @(
    '--add', 'Microsoft.VisualStudio.Workload.VCTools',
    '--add', 'Microsoft.VisualStudio.Component.VC.Tools.x86.x64',
    '--add', 'Microsoft.VisualStudio.Component.VC.Llvm.Clang',
    '--add', 'Microsoft.VisualStudio.Component.VC.Llvm.ClangToolset',
    '--add', 'Microsoft.VisualStudio.Component.Windows11SDK.26100',
    '--includeRecommended',
    '--wait'
)
Write-Host 'Abrindo o instalador (confirme a licença e o UAC na tela)...'
$p = Start-Process -FilePath $Dest -ArgumentList $vsArgs -PassThru -Wait
Write-Host "Instalador terminou com código $($p.ExitCode) (0 = ok, 3010 = ok mas pede reinício)."
