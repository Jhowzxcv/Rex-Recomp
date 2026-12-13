# Bloqueios externos

Só entra aqui o que depende de uma ação do proprietário (ou de terceiros).
Cada item diz exatamente o que fazer e como validar.

## B-001 — Arquivos originais do jogo (FECHADO com ressalva, 2026-12-13)

**Fechamento 13/12 13:41:** download concluído; varredura aprovada (Defender
antes e depois da extração, integridade do RAR, nenhum executável Windows);
`default.xex` de varejo íntegro, Title ID `415608AD`, Media ID `5C2E8DF3`,
versão 0.0.0.2 = versão base do XeMID do Redump. Arquivos em `assets/`
(T-014, `docs/REVERSE_ENGINEERING.md` § "Cópia em uso"). **Ressalva
permanente:** a cópia é um cópia de varejo, não um dump do disco do
proprietário; o pacote é a pasta extraída, sem como comparar com os hashes de
disco do Redump. Se o proprietário fizer o dump do próprio disco, trocar e
comparar o `default.xex` e os dados pelo SHA-256.

**Atualização 13/12 (início):** o proprietário está baixando, por conta própria, um
pacote do jogo de terceiros (RAR com senha, pacote "", )
para `C:\GenRexGame\`. 
assim. Ao terminar: `scan-game-archive.ps1` (Defender + estrutura + assinaturas)
→ `inspect_game.py` contra o Redump 56124 → `prepare-assets.ps1`. Se qualquer
etapa reprovar, nada é usado e o relatório volta para o proprietário.

**Situação:** nenhuma cópia em disco (busca completa em `C:`: nenhum `.xex`,
ISO de Xbox 360 nem contêiner GOD/STFS). Não baixamos o jogo da internet:
não encontrei venda digital ativa (o Antigravity relatou uma versão Games on
Demand de 2012 hoje fora da loja — não confirmado) e sites de ROM/ISO estão
fora de questão.

**O que é preciso:** uma cópia do disco de varejo de *Generator Rex: Agent of
Providence* (Xbox 360), extraída a partir do **seu** disco.

1. **Arquivos:** `default.xex` + todo o conteúdo do disco (dados de níveis,
   áudio, vídeo, interface). Se houver title update instalado no seu console,
   o `default.xex`/pacote do TU também é bem-vindo (opcional).
2. **Versão:** varejo final de Xbox 360, Title ID `415608AD` (confirmado na
   issue #1911 do Xenia). Preferência NTSC-U; segundo o Antigravity há um único
   disco EUA/Europa (serial AV-2221, sem região) — não confirmado. Nada de
   protótipo/beta.
3. **Formatos aceitos (qualquer um):**
   - pasta extraída do disco com `default.xex` na raiz;
   - imagem `.iso` do disco inteiro (XGD2) ou ISO "xiso" só da partição do jogo;
   - contêiner Games on Demand (pasta `415608AD\00007000\...`) se você tiver
     a versão digital na sua conta.
4. **Onde colocar:**
   - pasta extraída → `<repositório>\assets\`
     (de modo que exista `assets\default.xex`);
   - `.iso` ou contêiner → `C:\GenRexGame\` (eu extraio para `assets\`).
5. **Como obter do seu disco:** o leitor de DVD de PC comum não lê disco de
   Xbox 360. Caminhos usuais: console Xbox 360 desbloqueado (RGH/JTAG) copiando
   o disco pelo Aurora/FSD, ou leitor com firmware Kreon. Espaço: ~7–8 GB.
6. **Validação** (eu faço assim que os arquivos chegarem):
   ```powershell
   py -3.13 -I scripts\inspect_game.py assets
   py -3.13 -I scripts\inspect_game.py C:\GenRexGame\<arquivo>.iso
   ```
   Esperado: `title_id` = `415608AD`, região, versão e SHA-256 de todos os
   arquivos, que vou registrar em `docs/REVERSE_ENGINEERING.md`.

## B-002 — Visual Studio 2026 Build Tools (FECHADO, 2026-12-13)

**Resolução:** o proprietário aceitou UAC e licença; VS Build Tools 18.13
instalado (código 0). `check-env.ps1`: `[ok]` em VS 2026 + MSVC x64,
Clang 22.1.3 e Windows SDK 10.0.26100.0. A 1ª tentativa saiu com código 87
porque o script passava `--norestart` sem `--quiet`/`--passive` — corrigido
no commit `5816a6b`. Texto original abaixo, para referência.

**Situação:** não há Visual Studio, MSVC, Windows SDK nem Clang na máquina.
O ReXGlue exige o ambiente MSVC do VS 2026 + Clang ≥ 22. O instalador da
Microsoft pede **elevação (UAC)** e **aceite da licença** — decisões suas.

**Ação:** em um PowerShell normal (sem admin), rodar:
```powershell
pwsh <repositório>\scripts\install-vs-buildtools.ps1
```
O script baixa o bootstrapper oficial (`aka.ms/vs/18/stable`), confere a
assinatura da Microsoft e abre o instalador com MSVC x64, Windows 11 SDK
26100 e Clang marcados. Confirme a licença e o UAC. Espaço: ~8–10 GB.

**Validação:** `pwsh scripts\check-env.ps1` deve mostrar `[ok]` em
"VS 2026 + MSVC x64", "Clang >= 22" e "Windows SDK".

## Riscos sem dono externo (acompanhar)

- **Espaço em disco:** ~45 GB livres em `C:` após VS e SDK (13/12). Pela
  frente: RAR 3,6 GB + imagem extraída (até 7,8 GB) + `assets/` (até 7,8 GB) +
  build Debug do jogo com o SDK junto (estimativa 15–25 GB). Cabe com pouca
  folga. Se apertar: usar a ISO como `game_root` sem extrair (D-011) e/ou
  apagar o RAR depois de validado (decisão do proprietário); limpar
  `tools/_downloads` (~630 MB).
