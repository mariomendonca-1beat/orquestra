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
- **Status:** aprovada (aplicada em `prompts/lider.md` (regra 7), `prompts/dev.md` (passo 6) e `skills/orquestrador/SKILL.md`; demanda fluxo-agentes, 17/12/2026)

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
- **Status:** aprovada (aplicada em `prompts/lider.md` (regra 6) e `skills/orquestrador/SKILL.md`; demanda fluxo-agentes, 17/12/2026)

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
- **Status:** leitura dos dois vocabulários aprovada (aplicada em `scripts/orq-prs.jq`, `item_fila_pt`, demanda quadro-v2); "guardar e comparar o quadro antes e depois de atualizar o plugin" aprovada (aplicada em `scripts/orq-plugin-atualizar` (`foto_quadro`: o quadro antes e depois, diff e evento) e `skills/orquestrador/SKILL.md`; demanda fluxo-agentes, 17/12/2026)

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
- **Status:** aprovada (aplicada em `prompts/lider.md` (demanda de um repo só) e `prompts/dev.md` (passo 3): conferir a branch do checkout principal e da worktree depois de cada script do plugin; demanda fluxo-agentes, 17/12/2026); conferir depois não bastou com dois líderes no mesmo repo: o corte passou a ser o da L13

- **Recorrência (07/12):** de novo no loc-export-awlab (self-review) e no forecast-filtros (pr-open): o script do plugin deixou a worktree da demanda em `master`; a branch e os PRs no remoto ficaram certos.

## L8 — teste em STG pelo Chrome acha o que o self-review não acha

- **Data:** 08/12/2026 · **Demandas:** sazonal-datas, #5201 (kanban)
- **O que houve:** no teste em STG antes de mandar ao CS, a tela de Sazonais da Renuar mostrou as datas em MM/DD: o `useFormat` cai em en-US quando `clients.locale` é nulo (123 clientes em STG, incluindo Nalin e Renuar). Self-review, testes e review não pegaram, porque todos olharam o código com locale preenchido. No mesmo dia, o export do Smart Replenishment mostrou Store Name vazio para a Renuar (fora do escopo do card).
- **Causa:** não existe passo "testar em STG como o CS vai testar" entre o merge em homologação e o pedido de validação; o `/jp:qa` não está configurado (`qa: null`) no beta nem no plus-frontend.
- **Regra proposta:** depois do merge em STG (estado 6) e antes de pedir validação ao CS, um teste em STG pelo Chrome feito por um subagent novo, que recebe só os critérios de aceite do spec, os links dos PRs e o cliente (sem a conversa de implementação, para não herdar o viés). Ele só lê (escrita em STG e downloads seguem pedindo OK), não troca cliente (pede ao usuário) e devolve ✅/⚠️ por critério com o que viu. O Chrome é um só: o orquestrador enfileira os testes, um por vez.
- **Status:** aprovada (aplicada em `skills/orquestrador/SKILL.md`, `prompts/lider.md`, `prompts/teste-stg.md`, `scripts/orq` (`orq stg`), `scripts/orq-prs` e `scripts/orq-quadro.jq`; demanda teste-stg, 08/12/2026)

## L9 — `orq stg prompt` não acha os critérios em spec antigo (09/12/2026)
- **O que houve:** no primeiro uso do `orq stg sf-aprov-upload prompt`, o comando recusou: o spec (de 26/11) tem a seção como `## 5. Critérios de aceite (STG, cliente 150)`, e o `criterios_do_spec` só aceita `## Critérios de aceite`. O prompt foi montado à mão com o mesmo template.
- **Causa:** os specs antigos numeram as seções; o padrão do awk não admite número antes do título.
- **Regra proposta:** aceitar `## <n>. Critérios de aceite…` no `criterios_do_spec` (e teste com fixture numerada).
- **Status:** aprovada (aplicada em `scripts/orq` (`criterios_do_spec`) e `tests/run.sh`; demanda fluxo-agentes, 17/12/2026)

## L10 — teste em STG: upload no iframe do beta e critério desatualizado no spec (09/12/2026)
- **O que houve:** no teste do sf-aprov-upload (Ethos), o subagent não conseguiu subir nenhum arquivo: a tela roda num iframe de outra origem (app-beta-staging) e a extensão do Chrome não alcança o input de arquivo dentro dele. Ele também marcou ❌ no critério 13 (arquivo com a quantidade bruta) e ⚠️ no 1 (sem aba `_meta`), mas os dois foram mudados por decisões posteriores (§8.2 e §8.11 do spec, 27/11), que a seção "Critérios de aceite" não refletia.
- **Causa:** o template do teste não sabe do limite do iframe; e o spec acumula decisões em seções novas sem reescrever os critérios, que são a única régua que o testador recebe.
- **Regra proposta:** (1) no `prompts/teste-stg.md`, dizer que upload/seletor de arquivo dentro do iframe do beta não é alcançável: preparar os arquivos e devolver como pedido ao usuário; (2) no `prompts/lider.md`, toda decisão que muda um critério reescreve o critério na seção "Critérios de aceite".
- **Status:** aprovada (aplicada em `prompts/teste-stg.md` (upload no iframe vira pedido) e `prompts/lider.md` (Fase 1, passo 5); demanda fluxo-agentes, 17/12/2026)

- 2026-12-09 (supply-aprov): o `checks.sh` do `jp:pr-self-review` (plugin 0.48.0) marcou ❌ "Dependência fora da declaração: onebeatco/-#1193" porque leu o bullet "Não merjar antes de: - #1193" do rodapé (o próprio PR de HML do par) como PR de outro repo. Falso positivo do parser; o subagent de self-review julgou e seguiu. Vale reportar ao plugin.

- **2026-12-09 — forecast-filtros:** o pré-review automático da IA (fábrica do QA), publicado pela conta do Igor (revisor na topologia), virou um `review` derivado no Dev-flow e pôs o par de volta em `4` ("round / fix", vez do autor), mesmo com veredito "sem bloqueador". Saída usada: `/jp:pr-answer` curto, sem commit, no PR do pré-review (marcador `selfreview`) → `4a`. Ao ver um par em `4` logo depois de um pré-review da IA, conferir os eventos (`flow.sh` → obs.json, `derivado: true`) antes de procurar achado novo. Correção de raiz (excluir o pré-review da derivação, ou publicá-lo por conta que não é revisor) é do plugin/Igor.

- **2026-12-11 — supply-aprov (recorrência do item de 09/12 do forecast-filtros):** o re-stage do QA-33 D1 feito pelo Igor (revisor na topologia) deixou três comentários em 10/12, entre 21:59 e 22:00Z: o aviso "Replaced by PR #1233" no #805, o aviso "Staging round was replicated…" no #806 e a descrição do commit 545a92a1 gerada pela IA ("PR GERADO AUTOMATICAMENTE PELA IA (SCREEN-FIX…)") no #806. O Dev-flow contou os três como `review` derivado (`derivado: true`) e pôs o par em `4` (vez do Autor, `/jp:pr-answer`), sem nenhum pedido ao Autor: o único ponto, o número fora do i18n, já tinha sido corrigido no 3cb9aea13. Diagnóstico: `flow.sh --json`, ler `.obs.events` (os `derivado: true` e o `desde`) e os comentários do `desde`. Saída prevista: `/jp:pr-answer` curto no #806, sem código. A causa de raiz, avisos automáticos e textos gerados por IA publicados pela conta do revisor virarem rodada de review, é do plugin/Igor. Status: só registro.

## L11 — passada de UI antes do PR (15/12/2026)
- **O que houve:** a demanda skill-webdesign avaliou a skill pública `web-design-guidelines` (Vercel) em duas telas. Crua, ela dá muito ruído em tela madura: no Supply Flow Approval, ~80% dos 73 achados foram ruído, falso positivo ou contra o canônico. O falso positivo sistemático vem de ela não ler o componente importado (`Button srOnly` já tem nome acessível). No Heating Map, um protótipo, achou ~30 defeitos reais: botão só-ícone sem nome acessível, `toLocaleString('en-US')`, `$` fixo, abas sem `aria-selected`.
- **Causa:** nenhum gate nosso olhava acessibilidade, estado de controle e locale fixo na tela antes do review. As regras da Vercel, sem perfil, brigam com o canônico (`useFormat()`, `title-case-audit`, E-216).
- **Regra:** a passada de UI, com as regras reescritas sobre o canônico em `prompts/review-ui.md`, roda **uma vez**, num subagent novo, depois do commit e antes do PR, em repo de frontend. Ela só reporta. O dev corrige só o que é `[marcação]` (marcação, acessibilidade ou capitalização sem mudar comportamento, layout, fluxo ou dado). O que é `[pergunta]` vai ao líder. Não mudar funcionalidade que funciona.
- **Status:** aprovada (aplicada em `prompts/review-ui.md`, `prompts/dev.md`, `prompts/lider.md`, `scripts/orq` (`renderizar`, `{{REVIEWUI}}`) e `tests/run.sh`; demanda skill-webdesign, 15/12/2026)

## L12 — merge da LINHA no PR de PRD reabre a rodada de STG mesmo sem mudança da demanda (22/12/2026)
- **O que houve:** um PR de PRD já validado ficou em conflito com a LINHA depois do merge de outra demanda. A atualização da branch resolveu só imports, e os arquivos da demanda ficaram idênticos aos que já estavam em STG. Mesmo assim, o fluxo pediu para reabrir a rodada de HML (de `6b` para `6a`).
- **Causa:** o fluxo mede "a branch entrega algo que a Staging não tem" pelos commits da branch inteira, sem separar o que é da demanda do que veio da LINHA. Num repo sem merge-back, a Staging não tem os commits que entraram direto na LINHA. Ninguém previu que resolver o conflito custaria uma rodada e uma validação novas.
- **Regra (proposta, sem OK):** antes de atualizar a branch de um PR de PRD já validado, medir `git rev-list --count origin/<HML>..origin/<LINHA>`. Maior que zero num repo sem merge-back: avisar que a atualização reabre a rodada de STG (`6a`) e exige validação nova, e levar a escolha ao usuário antes do push.
- **Status:** registrada, aguardando OK.

## L13 — branch-open no checkout principal: dois líderes disputam o mesmo checkout (22/12/2026)
- **O que houve:** dois líderes rodaram o script do `/jp:branch-open` no checkout principal do mesmo repo, no mesmo minuto. O checkout alternou entre as branches dos dois, e o `orq dev` falhou porque a branch já estava em uso. Em outro repo, o corte abortou porque arquivos não rastreados do usuário existiam na LINHA. Os líderes consertaram à mão.
- **Causa:** o script do plugin faz `git checkout -b` na pasta em que roda. Conferir a branch depois (L7) não evita a disputa, e voltar o checkout desfaz o trabalho do outro líder.
- **Regra:** a branch da demanda é sempre cortada dentro da worktree da demanda: `git worktree add --detach <worktree> origin/HEAD` e o `branch-open` rodado nela, com todas as checagens dele. Nunca no checkout principal, nem com `--dry-run`. Repo sem topologia do fluxo: conferir o nome livre e `git switch --no-track -c <branch>` na worktree. A branch do checkout principal é conferida antes e depois.
- **Status:** aprovada (aplicada em `prompts/lider.md` (Fase 2), `scripts/orq` (`orq dev` aceita a worktree pronta) e `tests/run.sh`, 22/12/2026)

## L14 — "validado em STG" foi lido como liberação de PRD (22/12/2026)
- **O que houve:** o nosso teste em STG virava o evento `validado`, e a demanda passava a aparecer como pronta para PRD, sem o CS ter conferido. O próprio quadro dizia "Validado pelo CS" para qualquer PR validado, fosse quem fosse que validou.
- **Causa:** o evento `validado` diz que alguém validou, não quem. A regra de que o CS aprova antes de PRD só existia na memória do orquestrador, e nem os prompts nem o PR a mostravam ao revisor.
- **Regra:** toda demanda passa pela aprovação do CS antes de PRD. A única exceção é a liberação explícita do usuário para aquela demanda, nunca presumida. `validado` sem o CS leva antes, no PR de PRD, a dependência de produção sem PR "Aprovação do CS: <itens>", e toda mensagem ao revisor diz "não merjar em PRD até o CS aprovar". Rodada nova de STG depois da aprovação pede nova conferência do CS.
- **Status:** aprovada (aplicada em `skills/orquestrador/SKILL.md`, `prompts/lider.md`, `prompts/teste-stg.md`, `scripts/orq-quadro.jq` (rótulo "Validado em STG") e `tests/run.sh`; demanda orq-regra-cs, 22/12/2026)

## L16 — identidade git de um ensaio ficou gravada no repo e assinou commits de outras demandas (23/12/2026)
- **O que houve:** para ensaiar um merge numa worktree descartável, um líder rodou `git config user.name` e `git config user.email` com valores de teste. A identidade passou a valer no checkout principal e em todas as worktrees daquele repo. Por cerca de um dia, 21 commits de várias demandas saíram com esse autor, inclusive em PRs já publicados.
- **Causa:** numa worktree ligada, `git config` sem `--worktree` grava no `.git/config` compartilhado do repositório. Nenhum prompt proibia isso, e nada na orquestra conferia a identidade antes do commit.
- **Regra:** nunca rodar `git config` que grave chave em clone ou worktree dos repos; ensaio só com `git -c …` ou `GIT_AUTHOR_*`/`GIT_COMMITTER_*` no comando. O orq avisa (`dev`, `status` e `esperar` global) quando acha identidade local diferente da global, com o comando para remover, e não remove sozinho. Quem vê o aviso para antes de commitar e reporta; a identidade é corrigida, com OK, antes do commit.
- **Status:** aprovada (aplicada em `scripts/orq` (`identidade_linhas`), `prompts/lider.md` (regra 9), `prompts/dev.md` (regra 7), `prompts/espelho.md`, `skills/orquestrador/SKILL.md` e `tests/run.sh`; demanda orq-git-autor, 23/12/2026)
