# assets/ — arquivos originais do jogo (nunca versionados)

Coloque aqui a estrutura **extraída** do disco de *Generator Rex: Agent of
Providence* (Xbox 360), de modo que exista `assets/default.xex`.

Versão exigida: **varejo final de Xbox 360**, preferencialmente NTSC-U
(o disco catalogado é único para EUA/Europa, sem região). Title ID esperado:
`415608AD`. Nada de protótipo ou build incompleta.

Formatos aceitos:

1. **Pasta extraída** do disco (com `default.xex` na raiz) → copiar para cá.
2. **Imagem de disco** `.iso` (XGD2) → deixar em `C:\GenRexGame\` e extrair com
   `rexglue vfs dump` (ver `docs/REVERSE_ENGINEERING.md`), ou apontar
   `--title.game_root` para a ISO.
3. **Contêiner GOD/STFS** (versão Games on Demand) → extrair com `rexglue vfs dump`.

Validação:

```powershell
py -3.13 -I scripts/inspect_game.py assets          # Title ID, Media ID, versão, hashes
py -3.13 -I scripts/inspect_game.py C:\GenRexGame\jogo.iso   # confere assinatura GDFX
```
