---
name: demandas-prs
description: O quadro das demandas do orquestrador — uma tabela única (Demanda | Estado no fluxo | Com você? | O que fazer / quem), com link do card e dos PRs, ⚠ quando o PR é de outra pessoa e o flow aponta para você, nota curta com data e um Resumão no fim; estado e vez vêm da fila do /jp:flow. Recados prontos por pessoa e decisões pendentes só com --recados. Com slug ou --detalhe, as tabelas por PR (merge, conflito, eventos, alertas). Use quando o usuário disser "me atualiza das demandas", "como estão os PRs?", "teve merge?", "status das demandas", "o que falta para fechar X?", "o que eu mando pro Igor?" (este com --recados). Não confundir com my-open-prs (PRs abertos do autor, sem demandas nem ciclo).
argument-hint: "[slug] [--detalhe] [--rapido] [--recados] [--todas]"
---

# Quadro das demandas

Rode o comando da tabela, com **timeout de 600000 ms** no Bash (a fila do flow fria leva ~3 min), e
mostre a saída **como sai**: não reformate, não reordene, não resuma, não troque palavras.

| Chamada | Comando |
|---|---|
| `/demandas-prs` | `"${CLAUDE_PLUGIN_ROOT}/scripts/orq" prs --quadro` |
| `/demandas-prs --rapido` | `"${CLAUDE_PLUGIN_ROOT}/scripts/orq" prs --quadro --rapido` (fila em cache, mesmo velha; mostra a idade) |
| `/demandas-prs --recados` | `"${CLAUDE_PLUGIN_ROOT}/scripts/orq" prs --quadro --recados` (acrescenta Recados por pessoa e Decisões pendentes) |
| `/demandas-prs <slug>` | `"${CLAUDE_PLUGIN_ROOT}/scripts/orq" prs <slug>` (tabelas por PR daquela demanda) |
| `/demandas-prs --detalhe` | `"${CLAUDE_PLUGIN_ROOT}/scripts/orq" prs` (tabelas por PR de todas) |
| `--todas` | acrescente `--todas` (inclui concluídas) |

- Ordem das linhas: com você (✋ sim / ⚠ ver) → esperando outros → em PRD. ✋ = item seu no flow ou nota
  `decisão:`; ⚠ ver = PR de outra pessoa que o flow aponta para você (combinar com o autor).
- Só lê: GitHub (`gh api graphql`), a fila do `/jp:flow` (`flow-queue.mjs --summary`, ou `--resumo` antes do
  plugin 0.48.0, do plugin instalado no escopo de usuário, no checkout de cada repo; lê os dois vocabulários,
  inglês e legado; cache de 15 min em `demandas/.fila/`) e os arquivos das demandas (`card`, `nota`,
  `resumo.md` — o Resumão usa `## Onde está`, senão a última frase de `## O que foi feito`). Grava só caches em `demandas/`. Não precisa de herdr.
- Pessoas, nomes curtos dos repos, ordem de merge e TTL: `config/pessoas.json`. Contexto humano que não está
  no GitHub entra por `orq nota <slug> "<texto>"` (começando com `decisão:` vira ✋). Link do card ou do QA plan:
  `orq card <slug> <url>` (`orq card <slug> -` apaga).
- ⚠ só marca risco de quebrar produção; ℹ é sinal leve (STG fora de ordem é normal).

Depois da saída, no máximo **uma** linha sua, e só com o que o quadro não mostra (ex.: um agente
`blocked` que o orquestrador conhece). Para o passo canônico de uma demanda: `/jp:flow` na branch dela (até o plugin 0.47.0, `/jaguar-plus:flow`).

## Se algo falhar

- `gh` sem login: peça `! gh auth login`.
- "ℹ fila do flow indisponível em <repo> (<motivo>)": o quadro saiu com a heurística do orq para aquele repo.
  Plugin ausente ou antigo: `claude plugin update jaguar-plus@onebeat` (o usuário roda). Timeout: rode de novo
  ou use `--rapido`.
- Linha "GitHub não respondeu": o resto vale; rode de novo em instantes.
