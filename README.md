# orquestra

Orquestrador de demandas para Claude Code: uma sessão conversa com você e coordena outras
sessões Claude Code (um **líder** por demanda e um **dev** por repo) em panes do
[herdr](https://herdr.dev), com um gate humano no spec e PRs abertos pelas skills do
plugin `jaguar-plus`.

## Requisitos

- herdr (rodar dentro de uma pane: `HERDR_ENV=1`), `jq`, `git`
- Claude Code com o plugin `jaguar-plus` instalado
- Uma pasta raiz com os repos lado a lado; o plugin fica em `<raiz>/.orquestra/`

## Uso

```sh
claude --plugin-dir <raiz>/.orquestra     # e então: /orquestra:orquestrador
```

Comandos da mecânica: `scripts/orq ajuda`. Status dos PRs das demandas (merge, conflito, eventos do flow,
alertas): `scripts/orq prs`, ou `/orquestra:demandas-prs`; só lê e dispensa o herdr. Painel HTML local para bater o olho: o quadro agrupado por quem tem a vez (você, cada revisor, CS, líderes,
seguradas, podem fechar), com o mesmo cálculo do `orq prs --quadro`, e uma página por demanda (o que é, o que foi
feito, arquivos e PRs): `scripts/orq painel [--local] [--abrir]` gera `demandas/painel.html` e
`demandas/<slug>/resumo.html`; `nova`, `estado`, `fechar` e `segurar` o regravam sozinhos com dados locais, e
`orq prs` com os PRs já lidos. `scripts/orq segurar <slug> [motivo]` (ou `-` para soltar) põe a demanda em "Seguradas".
Para deixar uma aba aberta: o `orq esperar` global regrava o painel com leitura completa, em segundo plano, a cada
evento do GitHub ou fase nova e, sem evento, a cada `ORQ_PAINEL_MIN` minutos (padrão 15; `0` desliga; a hora da última
leitura completa fica em `demandas/.painel-completo.em`) (nunca duas leituras ao mesmo tempo: lock em `demandas/.painel.lock`), e a página
recarrega sozinha a cada ~2,5 min, na mesma rolagem, mostrando "atualizado às HH:MM" (a hora da medição).
`scripts/orq painel --servir [--porta N]` (padrão 8765) serve o painel em `http://127.0.0.1:N/`, só nesta máquina
(Python da biblioteca padrão, sem dependência nova), com o botão "Atualizar agora" (leitura completa na hora);
aberto como arquivo, o botão mostra o comando para rodar. Demandas criadas antes dos rótulos atuais:
`scripts/orq rotular` reaplica os nomes na lista de agentes do herdr. O quadro das demandas (situação, próximo passo e
quem, recados por pessoa, decisões): `scripts/orq prs --quadro`, ou `/orquestra:demandas-prs`; estado e vez vêm da fila do
`/jp:flow` (cache de 15 min em `demandas/.fila/`), pessoas e TTL em `config/pessoas.json`. O `orq esperar` do
orquestrador também acorda com eventos do GitHub nos PRs das demandas (linhas `github …`). Testes: `bash tests/run.sh`.

Comandos do plugin jaguar-plus: a documentação daqui escreve `/jp:` e os subcomandos em inglês (ADR 0019 do plugin).
Até o plugin 0.47.0 o prefixo é `/jaguar-plus:` e os subcomandos são os em português; o orq lê o plugin instalado
(`scripts/orq-plugin.sh`) e usa o nome que funciona na máquina: nos prompts que renderiza (`{{JP}}`,
`{{DEVFLOW_LOGIN}}`), no `orq falar` (uma mensagem que começa com `/jp:` ou `/jaguar-plus:` sai com o prefixo
instalado) e nos textos do quadro e do painel.
## Plugin em dia

`scripts/orq plugin-diario instalar [HH:MM]` agenda no launchd (seg a sex, padrão 08:00) o
`scripts/orq-plugin-atualizar`: ele atualiza o marketplace `onebeat` e, se saiu versão nova do
`jaguar-plus`, roda `claude plugin update` no escopo de usuário e nos repos `jaguar-beta`,
`jaguar-plus` e `jaguar-plus-frontend`. Nunca aceita comando declarado pelo marketplace: se o
update pedir confirmação, só avisa. Versão nova vira notificação do macOS e evento no `orq esperar`
global (com o trecho do CHANGELOG e destaque quando o prefixo dos comandos muda: reinicie ou
`orq reviver` as sessões); o `orq status` mostra a linha do plugin. Sem novidade, só registra a
checagem; falha do marketplace avisa na 2ª seguida. `orq plugin-diario status | remover | agora`;
logs em `demandas/.plugin-diario/`.

Antes de comparar, o `orq-plugin-atualizar` guarda o quadro (`orq prs --quadro`, com a fila relida pelo
plugin da hora) antes e depois do update. Se mudou, grava `quadro-<antiga>-<nova>.diff` e manda um evento ao
`orq esperar` (lição L5).

Prompts dos agentes em `prompts/`: o `dev.md` recebe o mapa "tipo de mudança → skill" do repo
(`prompts/mapa-skills/<repo>.md`, no lugar da linha `{{MAPA_SKILLS}}`), e o `mockup.md` é o subagent de
contexto limpo que desenha as 3 opções de um componente que falta no catálogo e na lib (demanda fluxo-agentes).
Os mapas trazem no topo a data e o commit medidos; `scripts/orq mapas [repo]` diz se algum cita skill que não existe mais
no `origin/HEAD` do clone local (confere só a 2ª coluna das tabelas: skill citada fica nela).

Design completo: `docs/specs/2026-10-09-orquestrador-design.md`.

O estado das demandas fica em `demandas/`, fora do git.
