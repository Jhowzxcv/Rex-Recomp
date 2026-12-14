# assets/ — arquivos do jogo (nunca versionados)

Esta pasta é preenchida pelo `setup/setup.bat` (ou por
`scripts/prepare-assets.ps1`) a partir da cópia do jogo que você deixa em
`game/`. Não precisa mexer aqui.

Depois do setup ela tem o jogo extraído (`default.xex` na raiz) e, em
`metadata/`, as conquistas e o ícone do título que o `rexglue init achievements`
tira do `default.xex`.

Versão exigida: **varejo final de Xbox 360** (disco único EUA/Europa), Title ID
`415608AD`. Nada de protótipo ou build incompleta.

Conferência manual:

```powershell
py -3.13 -I scripts/inspect_game.py assets          # Title ID, Media ID, versão, hashes
py -3.13 -I scripts/inspect_game.py game\jogo.iso    # confere a assinatura GDFX de uma ISO
```