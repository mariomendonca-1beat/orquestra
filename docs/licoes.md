# Lições do orquestra

Registro de tropeços do fluxo (orquestrador e líderes) e da regra que evitaria cada um.

Como funciona:
- O orquestrador registra aqui **automaticamente** cada lição: o que houve, a causa e a regra proposta. Registrar não muda comportamento nenhum.
- A regra só entra em `prompts/lider.md`, `prompts/dev.md` ou `skills/orquestrador/SKILL.md` **com aprovação do usuário**. Ao aplicar, marcar o status e onde entrou.
- Status: `proposta` → `aprovada (aplicada em <arquivo>)` | `descartada (<motivo>)`.

---

## L1 — push em branch com rodada de HML merjada reabre a rodada sem aviso

- **Data:** 03/12/2026 · **Demanda:** catalog-cd (jaguar-plus-frontend #465, PR do Igor assumido)
- **O que houve:** para resolver o conflito do #465 contra `production`, o líder propôs dar push de um merge de `production` na branch. O usuário aprovou e o push foi feito. Depois disso, o `/jp:flow` passou o #465 para `6a` (rodada de HML a reabrir, `pr-open --restage-via-merge`). Esse comando tem `disable-model-invocation` e precisa ser digitado por uma pessoa.
- **Causa:** o fluxo trata qualquer commit depois do merge da rodada de HML como rodada nova, mesmo um merge que não muda o que o PR entrega. O líder não mediu o efeito no flow antes de propor o push, e o orquestrador repassou a proposta sem perguntar. A rodada nova era inevitável, porque resolver o conflito exige commit. O que faltou foi avisar o custo antes.
- **Regra proposta:** antes de propor push numa branch cuja rodada de HML já foi merjada, o líder roda o `/jp:flow` (ou raciocina pelo estado) e diz na proposta: "isso reabre a rodada de HML (6a); o próximo passo é `<comando>`, e quem dispara é `<pessoa>`". O orquestrador cobra essa linha antes de levar o OK ao usuário.
- **Status:** proposta

## L2 — PR de outra pessoa assumido foi para o líder da demanda dependente

- **Data:** 03/12/2026 · **Demanda:** catalog-cd (#465 do Igor)
- **O que houve:** o usuário disse "vamos pegar esse PR, vamos resolver o conflito", e o orquestrador mandou o trabalho ao `lider-catalog-cd`. O usuário esperava um líder novo.
- **Causa:** instrução ambígua sobre qual líder, e o orquestrador decidiu sem perguntar.
- **Regra proposta:** ao assumir PR de outra pessoa, propor uma demanda nova com líder próprio, em que a demanda dependente só espera. Na dúvida sobre qual líder, perguntar antes de delegar.
- **Status:** proposta (preferência já gravada na memória do orquestrador; falta decidir se entra na SKILL)

## L3 — o ensaio de um comando não listou tudo o que ele escreve no GitHub

- **Data:** 03/12/2026 · **Demanda:** catalog-cd (#465 → rodada #631)
- **O que houve:** o `/jp:pr-open --restage-via-merge` abriu o #631 e postou um comentário-ponteiro no PR de PROD #465 (PR do Igor). O ensaio do líder não avisou desse comentário, e a regra é não comentar em PR sem OK.
- **Causa:** o ensaio descreveu só a branch e o PR novo, não todos os efeitos colaterais do script (comentários, edição de corpo, eventos).
- **Regra proposta:** antes de pedir que o usuário dispare uma skill do fluxo, o líder lista **tudo** o que ela escreve no GitHub (PRs, comentários, corpo, eventos), lendo a skill ou o script, e o orquestrador repassa essa lista junto com o pedido.
- **Status:** proposta

## L4 — validado em PR de outra pessoa é recusado pelo Dev-flow

- **Data:** 03/12/2026 · **Demanda:** catalog-cd (#465 do Igor)
- **O que houve:** tentamos gravar o `validado` do #465 pelo terminal do líder, e o Dev-flow recusou (`SO_AUTOR_OU_REVISOR`). Só o Autor (Igor) ou um Revisor (Guilherme, purian) valida. Antes disso, o classificador também já tinha barrado a tentativa do líder.
- **Causa:** assumir a rodada de um PR não faz de nós o Autor no Dev-flow. Ninguém conferiu o papel antes de propor a gravação.
- **Regra proposta:** em PR de outra pessoa, o validado é pedido ao Autor ou a um Revisor, com a nota pronta. O orquestrador não propõe gravar por nós.
- **Status:** proposta

## L5 — atualizar o plugin mudou o vocabulário da fila e o quadro errou a vez

- **Data:** 07/12/2026 · **Demanda:** orquestra (quadro `orq prs --quadro`)
- **O que houve:** depois de atualizar o plugin jaguar-plus de 0.47.0 para 0.48.0 (estados e avisos do motor em inglês), o quadro passou a pôr "Você" na validação do CS (estado 6) e na liberação de PRD (6b), e sumiram os recados do CS e o merge do beta #785 para o Guilherme.
- **Causa:** o mapeamento estado→pessoa do orq-quadro.jq lê o vocabulário antigo, e ninguém comparou o quadro antes e depois da atualização.
- **Regra proposta:** antes de atualizar o plugin, guardar o quadro; depois, rodar de novo e comparar. O quadro lê os dois vocabulários até a 0.49.0.
- **Status:** leitura dos dois vocabulários aprovada (aplicada em `scripts/orq-prs.jq`, `item_fila_pt`, demanda quadro-v2); "guardar e comparar o quadro antes e depois de atualizar o plugin" continua proposta

## L6 — o card puxado do kanban veio sem comentários, Mystery Analysis e PRs ligados

- **Data:** 07/12/2026 · **Demanda:** puxar 5 cards do kanban (sazonal-datas, catalog-repl-saz e outras)
- **O que houve:** os briefs saíram só com a descrição do card. Faltou o comentário do Basílio no #6419 ("não podemos ter alerta de espelho"), a Mystery Analysis MYS-73 do Igor sobre o mesmo card, e o par em rascunho do Igor (beta #1022/#1023) para o #6418. Os líderes escreveram specs propondo coisas já descartadas ou já começadas.
- **Causa:** a leitura do card pela API usou o campo errado dos comentários (`content`/`body`; o certo é `message`), não abriu a seção "Mystery Analysis" do card e não procurou PRs pelo número do card.
- **Regra proposta:** ao puxar um card, o brief leva: descrição, comentários (`/api/tasks/<id>/comments`, campo `message`), anexos (pelo menos os nomes e o sprint-prep-report), a Mystery Analysis ligada (se houver) e a busca `gh pr list --search "<nº do card>"` nos 3 repos.
- **Status:** proposta

## L7 — o branch-open no checkout principal trocou a branch do usuário

- **Data:** 07/12/2026 · **Demanda:** loc-export-awlab
- **O que houve:** o script do `/jp:branch-open` trocou a branch do checkout principal do jaguar-plus-frontend (estava em `feat/catalog-management-coluna-tag`) ao cortar a branch da demanda. Sem mudanças pendentes, o líder devolveu o checkout à branch original e criou a worktree.
- **Causa:** o branch-open corta a branch no repositório atual; rodado a partir do checkout principal, ele mexe no que o usuário tem aberto.
- **Regra proposta:** o líder/dev roda o branch-open (ou `git worktree add -b`) a partir da worktree da demanda, nunca no checkout principal; antes, conferir `git branch --show-current` do checkout principal e confirmar que nada mudou depois.
- **Status:** proposta

- **Recorrência (07/12):** de novo no loc-export-awlab (self-review) e no forecast-filtros (pr-open): o script do plugin deixou a worktree da demanda em `master`; a branch e os PRs no remoto ficaram certos.

## L8 — teste em STG pelo Chrome acha o que o self-review não acha

- **Data:** 08/12/2026 · **Demandas:** sazonal-datas, #5201 (kanban)
- **O que houve:** no teste em STG antes de mandar ao CS, a tela de Sazonais da Renuar mostrou as datas em MM/DD: o `useFormat` cai em en-US quando `clients.locale` é nulo (123 clientes em STG, incluindo Nalin e Renuar). Self-review, testes e review não pegaram, porque todos olharam o código com locale preenchido. No mesmo dia, o export do Smart Replenishment mostrou Store Name vazio para a Renuar (fora do escopo do card).
- **Causa:** não existe passo "testar em STG como o CS vai testar" entre o merge em homologação e o pedido de validação; o `/jp:qa` não está configurado (`qa: null`) no beta nem no plus-frontend.
- **Regra proposta:** depois do merge em STG (estado 6) e antes de pedir validação ao CS, um teste em STG pelo Chrome feito por um subagent novo, que recebe só os critérios de aceite do spec, os links dos PRs e o cliente (sem a conversa de implementação, para não herdar o viés). Ele só lê (escrita em STG e downloads seguem pedindo OK), não troca cliente (pede ao usuário) e devolve ✅/⚠️ por critério com o que viu. O Chrome é um só: o orquestrador enfileira os testes, um por vez.
- **Status:** aprovada (aplicada em `skills/orquestrador/SKILL.md`, `prompts/lider.md`, `prompts/teste-stg.md`, `scripts/orq` (`orq stg`), `scripts/orq-prs` e `scripts/orq-quadro.jq`; demanda teste-stg, 08/12/2026)
