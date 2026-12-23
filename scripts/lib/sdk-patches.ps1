# Rex-Recomp — autor: Jhowzxcv (https://github.com/Jhowzxcv)
<#
  Mantém as correções do projeto (patches/rexglue-sdk/*.patch, em ordem de nome)
  aplicadas ao submódulo do SDK, que aponta para o repositório oficial do ReXGlue.

  Pode rodar a cada build: se já estão aplicadas, não toca em nada. Quando os
  patches mudam (git pull), desfaz os antigos, guardados na pasta git do submódulo,
  e aplica os novos. Nunca descarta mudanças que não vieram de um patch.

  Para trabalhar no código do SDK: $env:GENREX_SDK_PATCHES = 'manual'.
#>

function Sync-GenRexSdkPatches {
    [CmdletBinding()]
    param(
        [string] $Sdk = (Join-Path (Get-GenRexRoot) 'third_party\rexglue-sdk'),
        [string] $PatchDir = (Join-Path (Get-GenRexRoot) 'patches\rexglue-sdk')
    )
    if ($env:GENREX_SDK_PATCHES -eq 'manual') { Write-Host 'patches do SDK: modo manual, nada aplicado'; return }

    # Sem isto, "git -C" cairia no repositório de fora e ignoraria os patches em silêncio.
    $top = git -C $Sdk rev-parse --show-toplevel 2>$null
    if (-not $top -or [IO.Path]::GetFullPath($top) -ne [IO.Path]::GetFullPath($Sdk).TrimEnd('\')) {
        throw "$Sdk não é um clone do SDK — rode: git submodule update --init --recursive"
    }
    $record = Join-Path (git -C $Sdk rev-parse --absolute-git-dir) 'genrex-patches'
    $list = { param($dir) @(Get-ChildItem -LiteralPath $dir -Filter *.patch -File -ErrorAction SilentlyContinue | Sort-Object Name | ForEach-Object FullName) }
    $wanted = @(& $list $PatchDir)
    $old = @(& $list $record)

    # Tudo num arquivo só: com vários, o git confere cada patch contra o disco, sem os
    # anteriores, e recusa um que mexa perto do que outro mudou.
    $apply = {
        param([string[]] $files, [string[]] $flags)
        $joined = "$record.tmp"
        try {
            $stream = [IO.File]::Create($joined)
            try { foreach ($f in $files) { $bytes = [IO.File]::ReadAllBytes($f); $stream.Write($bytes, 0, $bytes.Length) } }
            finally { $stream.Dispose() }
            git -C $Sdk apply --whitespace=nowarn @flags $joined 2>&1
        } finally { Remove-Item -LiteralPath $joined -Force -ErrorAction SilentlyContinue }
    }
    # Com -R, o próprio git (2.30 ou mais novo) vai do último para o primeiro.
    # Só para conferir: ao desfazer tudo junto, um arquivo criado por um patch e mudado por
    # outro ficaria para trás, e o patch que o cria não entraria de novo.
    $undo = {
        param([string[]] $files, [string[]] $flags)
        $null = & $apply $files (@('-R', '--check') + $flags)
        if ($LASTEXITCODE -ne 0) { return $false }
        if ($flags -contains '--check') { return $true }
        for ($i = $files.Count - 1; $i -ge 0; $i--) {
            $null = & $apply @($files[$i]) (@('-R') + $flags)
            if ($LASTEXITCODE -ne 0) { return $false }
        }
        $true
    }
    $save = {
        if (Test-Path -LiteralPath $record) { Remove-Item -LiteralPath $record -Recurse -Force }
        New-Item -ItemType Directory -Force -Path $record | Out-Null
        if ($wanted) { Copy-Item -LiteralPath $wanted -Destination $record }
    }

    $sameSet = $old.Count -eq $wanted.Count -and
        -not (Compare-Object @($wanted | ForEach-Object { (Get-FileHash $_).Hash }) @($old | ForEach-Object { (Get-FileHash $_).Hash }))
    # Conjunto diferente do registrado: se o antigo ainda sai, pode haver patch retirado a desfazer.
    if ($wanted -and ($sameSet -or -not $old -or -not (& $undo $old @('--check'))) -and (& $undo $wanted @('--check'))) {
        if (-not $sameSet) { & $save }
        Write-Host "patches do SDK: $($wanted.Count) já aplicado(s)"
        return
    }
    if (-not $wanted -and -not $old) { return }
    $undone = $false
    if ($old -and (& $undo $old @('--check'))) {
        if (-not (& $undo $old @())) { throw "não deu para desfazer os patches antigos do SDK em $Sdk" }
        $undone = $true
    }
    if ($wanted) {
        $out = & $apply $wanted @()   # o git não grava nada se alguma parte não encaixar
        if ($LASTEXITCODE -ne 0) {
            if ($undone) { $null = & $apply $old @() }   # volta ao estado em que estava
            throw ("os patches de patches/rexglue-sdk não encaixam no SDK em ${Sdk}: ele tem mudanças locais ou está em outra versão. " +
                   "Para voltar ao original (apaga essas mudanças): git -C third_party/rexglue-sdk checkout -- .  " +
                   "Git: $(($out | Select-Object -First 3) -join ' | ')")
        }
    }
    & $save
    Write-Host "patches do SDK: $($wanted.Count) aplicado(s)"
}
