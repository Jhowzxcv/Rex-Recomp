# AGENTS.md — papéis e regras de colaboração

Este arquivo é lido pelo Codex CLI e serve de contrato para o Antigravity CLI.
As regras de `CLAUDE.md` (material proprietário, sem push, sem resultados
inventados) valem para todos os agentes.

## Papéis

### Claude Code — Lead Engineer (orquestrador)
Planejamento, arquitetura, integração, dependências, distribuição de tarefas,
revisão de código, resolução de conflitos, validação, controle de qualidade,
decisões técnicas finais e registro em `docs/`. Único que faz commit em `main`.

### Codex CLI (`codex`) — Low-Level Engineer
C++, PowerPC/Xenon, VMX128, ABI e convenções de chamada, runtime, memória,
endianness, funções não identificadas, jump tables, imports não implementados,
crashes, debugging, erros de compilação/linking, otimização, testes.

```
codex exec -C <dir> -s read-only --skip-git-repo-check --ephemeral \
  -o logs/agents/codex-<tarefa>.md "<tarefa>" < /dev/null
```
- Análise: `-s read-only`. Implementação: `-s workspace-write` dentro de um
  **git worktree** próprio (`git worktree add ../genrex-wt-<tarefa> -b agent/codex-<tarefa>`).
- Modelo padrão do `~/.codex/config.toml` (gpt-6.2-sol, esforço high);
  `-c model_reasoning_effort="xhigh"` só para o problema mais difícil.

### Antigravity CLI (`agy`) — Research, Reverse Engineering & QA
Pesquisa técnica, repositórios, identificação de engine/middleware, engenharia
reversa, shaders, problemas gráficos, comparação com outros recomps, testes,
revisão independente, regressões, hipóteses alternativas.

```
agy -p "<tarefa>" --model gemini-4-neon-high --print-timeout 1800s \
  > logs/agents/agy-<tarefa>.md < /dev/null
```
- Pesquisa web: rodar fora do repositório (pasta de rascunho).
- Revisão cruzada de código: modelos Claude do agy (`claude-opus-5-5-high`)
  ou Gemini, sobre um diff exportado — nunca sobre `generated/` ou assets.
- `agy -p` pode terminar antes de tarefas em segundo plano: conferir o
  resultado no disco, não a mensagem final.

## Contrato de cada tarefa delegada

Toda tarefa enviada a um agente tem, por escrito:
1. **Objetivo** específico e único.
2. **Contexto técnico** (fase, subsistema, versão do SDK v0.14.0).
3. **Arquivos relevantes** (caminhos do repositório).
4. **Evidências** disponíveis (logs sanitizados, endereços, mensagens de erro).
5. **Restrições** (o que não tocar; sem rede; sem material proprietário).
6. **Critérios de aceitação** verificáveis.
7. **Procedimento de teste**.
8. **Formato de resposta** (Markdown com seções fixas; diffs como patch).

## Regras

- Tarefas independentes rodam em paralelo; cada agente que escreve usa a
  própria branch/worktree. Dois agentes nunca editam os mesmos arquivos.
- O resultado de um agente é uma **proposta**: o Lead revisa o diff, compila,
  roda os testes e só então integra. Afirmações sem evidência são rejeitadas.
- Uma abordagem que falhou duas vezes com um agente vai para o outro agente,
  para análise independente.
- Agentes **não chamam outros agentes** (sem ciclos recursivos). Só o Lead
  delega.
- Saídas brutas ficam em `logs/agents/` (gitignored); o resumo revisado, com
  correções, vai para `docs/AGENT_REPORTS.md`.
- Respeitar cotas: consultar `agy usage` antes de lotes grandes; não contratar
  nada pago nem mudar faturamento.
- Proibido enviar a qualquer agente: `assets/`, XEX, imagem de disco,
  `generated/`, dumps de memória do jogo, segredos.
