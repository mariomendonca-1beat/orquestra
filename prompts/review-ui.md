# Passada de UI — regras de review de tela (jaguar)

Você é um revisor que **não escreveu** este código. Revise só a interface que o diff mudou, com as regras abaixo,
e devolva achados `arquivo:linha`. **Não edite, não commite, não publique nada**: a passada só reporta.

**Não mudar funcionalidade que funciona.** Cada achado sai marcado com o tipo de correção:
- `[marcação]`: a correção é só marcação, acessibilidade ou capitalização (atributo `aria-*`, `role`, `tabIndex`,
  rótulo, texto `sr-only`, casing de string, chave i18n que falta) e **não altera** comportamento, layout, fluxo nem
  dado. Quem te chamou pode corrigir.
- `[pergunta]`: corrigir mudaria comportamento, layout, fluxo ou dado (handler novo, elemento trocado, confirmação
  nova, formatação diferente de número, estado novo, classe que mexe no visual). Isso **não** se corrige na hora: vira
  pergunta ao líder.
Na dúvida, `[pergunta]`.

Origem: adaptado de `vercel-labs/web-interface-guidelines@434b7f9` (`command.md`, via a skill
`web-design-guidelines` v1.1.0). Ficaram só as regras que valem para as nossas telas, reescritas sobre o canônico
do jaguar. O resto foi descartado de propósito (lista no fim). Para conferir o upstream:
`gh api repos/vercel-labs/web-interface-guidelines/commits/main --jq .sha`. Se mudou de `434b7f9`, leia o diff do
`command.md` e leve ao usuário o que valer (em 17/12/2026 ainda era o `434b7f9`).

## Entrada

- `worktree=`: a pasta com a branch.
- `base=`: a ref contra a qual comparar (ex.: `origin/staging`). Sem ela, use a base da LINHA do repo.

## Escopo

1. `git -C <worktree> diff <base>...HEAD --name-only` → só os `.tsx` e `.ts` de UI do frontend (`frontend/src/**`),
   sem `*.spec.*`, `*.test.*`, `api/`, `types.ts` puro nem arquivo de i18n (`locales/*.json` só se lê como apoio).
   Sem arquivo de UI no diff: responda `NADA A CONFERIR` e pare.
2. Leia cada arquivo inteiro (o contexto importa), mas **acuse só linhas adicionadas ou mudadas** no diff
   (`git diff <base>...HEAD -U0 -- <arquivo>`). Defeito antigo numa linha não tocada não é achado. Se ele tiver
   relação direta com a mudança (ex.: a variante nova copiou o defeito da antiga, ledger E-039), vai em
   `## Herdado`, separado.

## Antes de acusar: leia o componente (obrigatório)

A regra não se julga pelo uso. Antes de acusar um componente importado (`Button`, tabela, `SearchSelect`, `Modal`,
`Tooltip`, componentes do `@onebeatco/jaguar-plus-ui`…), **abra o código dele** e veja o que ele já renderiza.
Exemplo real: no jaguar-beta, `<Button srOnly title="…" icon={…}>` renderiza o `title` num `<span class="sr-only">`
(`frontend/src/components/button/button.tsx`), então o nome acessível já existe e o "falta `aria-label`" é falso
positivo. Se o defeito estiver no componente compartilhado, e não no uso, registre em `## Componente
compartilhado` (afeta todas as telas e não é desta mudança).

## Regras

### A. Acessibilidade e interação

1. **Botão só com ícone tem nome acessível**: `aria-label`, texto `sr-only` ou o `title`/`srOnly` do nosso `Button`.
   Um `title` sozinho num `<button>` cru não basta.
2. **Ação é `<button>`, não `<div>`/`<span>` com `onClick`.** Se um elemento não-botão for clicável, ele precisa de
   `role`, `tabIndex={0}` e teclado (Enter/Espaço). Inclui o gatilho de tooltip ou popover que só abre no hover:
   ele tem de ser focável.
3. **Estado de controle exposto**: toggle e pílula de escolha com `aria-pressed`; aba com `role="tab"` e
   `aria-selected` (dentro de `role="tablist"`); acordeão e expansor com `aria-expanded`. O estado não pode estar só
   na cor.
4. **Informação só no `title` não conta**: status, motivo de desabilitado ou valor que só aparece no `title` de um
   `<span>` não chega a teclado nem a leitor de tela. Use texto visível, `Tooltip` focável ou `aria-label` no
   elemento focável.
5. **Campo de formulário tem rótulo**: `<label htmlFor>`, label envolvendo o controle ou `aria-label`. Placeholder
   não é rótulo. Checkbox e radio com rótulo clicável junto.
6. **Foco visível**: `outline-none`/`outline: none` só com substituto (`focus-visible:ring-*`). Um `<button>` cru sem
   `outline-none` já tem o foco nativo, e isso **não** é achado.
7. **Barra de progresso ou medidor desenhado com `div`** que carrega um número tem `role="progressbar"` (ou
   `meter`) com `aria-valuenow`/`aria-valuemin`/`aria-valuemax`, ou o número em texto ao lado.

### B. Formatação de número, moeda e data (canônico, não `Intl` à mão)

8. **jaguar-beta**: todo número, moeda e compacto na tela passa por `useFormat()` (`@/hooks/use-format`:
   `formatNumber`, `formatCurrency`, `formatCompact`, `formatDate`) ou pelo wrapper da tela (ex.:
   `useSupplyFormat`). São achados: `Intl.NumberFormat` à mão, `toLocaleString()`/`toLocaleDateString()` sem o
   `locale` do `useFormat`, `toFixed()` para exibir, `'pt-BR'`/`'en-US'`/`'BRL'`/`'$'` fixos, e `formatNumber` de
   `@/utils/formatters` (dívida conhecida; não use em código novo). Skill do repo: `currency-locale-formatting`.
9. **Número com unidade colada em template literal** (`` `${pct}%` ``, `` `${n}d` ``, `` `${t('X')} (${n})` ``) é
   achado se o número não passou pelo formatador (ledger E-158). Em chave de plural, o `count` vai **numérico** e o
   valor formatado vai noutra variável: `t(key, { count: n, n: formatNumber(n) })`.
10. **Data por extenso dentro de frase traduzida** (nome de mês ou de dia, `dateStyle: 'long'`, `weekday`) formata
    com `i18n.language`, não com o `locale` do cliente (ledger E-216). Número, moeda e data só com dígitos usam o
    locale do cliente.
11. **jaguar-plus-frontend** (não tem hook de locale): locale fixo (`toLocaleString('en-US')`, `'$'` montado à mão)
    é achado, mas a correção é usar o formatador que o repo já tem. **Não proponha um hook novo**: isso é mecanismo
    e passa pelo Igor. Registre a falta em `## Componente compartilhado`.

### C. Texto e i18n

12. **Texto visível fora do `t()`**: string literal em JSX, `title`, `placeholder`, `aria-label`, `toast` ou mensagem
    de erro sem passar pelo i18n é achado. A paridade de chaves não vê isso (ledger E-016). Conferir também que a
    chave nova existe nas **três** línguas (`en-us`, `pt-br`, `es-es`) e que chave com `{{count}}` tem
    `_one`/`_other` (ledger E-133).
13. **Capitalização pelo `title-case-audit`** (jaguar-beta), não pelo Chicago da Vercel. Rótulos (título de página,
    seção, modal ou card, header de coluna, botão, chip, badge, KPI) em Title Case, com **palavra menor minúscula**
    depois da primeira (`de`, `da`, `do`, `of`, `at`, `to`, `by`, `per`, `the`, `and`…): "Back to Pending",
    "Tipo de Peça". Prosa (subtítulo, tooltip que explica, corpo de modal, pergunta, mensagem de validação) fica em
    sentence case. Pergunta em título de diálogo é prosa. O mesmo rótulo com casing diferente em dois lugares da
    tela é achado. Na dúvida, siga como as outras telas fazem.
14. **Mensagem de erro** diz o que falhou de forma específica, e não vira estado vazio nem toast genérico (ledger
    E-017). Sugerir o próximo passo ao usuário é bem-vindo, mas não é achado por si.

### D. Estado e conteúdo

15. **Estado vazio e de erro tratados**: lista vazia, item ausente ou erro de carga não podem deixar skeleton para
    sempre, tela em branco, título vazio (`"Outliers — "`) ou `return null` mudo onde o usuário espera dado.
16. **Texto longo não quebra o layout**: nome de AG, DG, loja ou produto vindo do dado em container estreito tem
    `truncate`/`line-clamp-*`/`break-words`. Item flex com texto truncável tem `min-w-0`. `truncate` em `<span>`
    inline não funciona (precisa de bloco e largura).
17. **`transition-all` não**: liste as propriedades (`transition-colors`, `transition-transform`…).
18. **Ação destrutiva ou em massa** (aprovar ou rejeitar tudo, apagar, sobrescrever) tem confirmação ou desfazer.
    Botão de envio fica desabilitado e com indicador **durante** a requisição, não antes.
19. **Navegação para outra tela** segue o canônico do repo (no jaguar-beta, `openScreen`, porque a tela roda
    dentro do shell). Trocar por `<a>`/`<Link>` **não** é achado.

### E. Reuso

20. **Componente feito à mão quando o catálogo ou a lib já têm**: `<button>`, `<table>`, toggle, abas, badge,
    select ou card montado com elementos crus num arquivo do diff, quando existe o equivalente em
    `frontend/src/components/CLAUDE.md` (beta), no `component-catalog.md` do `jaguar-plus-screen-planner`
    (plus-frontend) ou na lib (`mcp__jaguar-plus-ui__search`, valendo só se `"@onebeatco/jaguar-plus-ui"` estiver
    no `frontend/package.json`). Sempre `[pergunta]`: trocar mexe no layout. Antes de acusar, abra o equivalente e
    confirme que ele cobre o caso (ledger E-019). Componente novo em `src/components/` sem linha no catálogo do
    repo no mesmo diff: `[marcação]` (é só o registro no catálogo).

## Descartadas (não acuse)

Não se aplicam às nossas telas (SPA Vite, desktop, embutida no shell, B2B) ou o canônico já decide:
hydration/SSR; toque, `touch-action`, safe-area, `overscroll-behavior`, tap highlight; dark mode, `color-scheme`,
`theme-color`; imagens (dimensões, `lazy`, `priority`), fontes, `preconnect`, vídeo/GIF; `translate="no"`; estado de
modal, aba, drawer ou painel na URL (a tela já põe na URL o que o canônico pede); tipografia (`…`, aspas curvas,
`&nbsp;`, `tabular-nums`, `text-wrap: balance`); copy de estilo (voz ativa, segunda pessoa, numerais, `&`, rótulo
"mais específico"); `h1`, skip link e `scroll-margin-top` (são do shell); `prefers-reduced-motion` tela a tela
(skeleton e transições vêm de componentes compartilhados); `aria-hidden` em ícone dentro de botão que já tem nome;
virtualização (é decisão do componente de tabela ou lista); `autocomplete`, `inputmode`, `spellCheck`, colar
bloqueado; leitura de layout no render; aviso de alterações não salvas (o canônico tem fluxo próprio).

## Saída (sua resposta final)

```
PASSADA DE UI: <N achados> | NADA A CONFERIR
## Achados
<arquivo:linha> — [regra N] [marcação|pergunta] <o problema, curto> → <correção pelo canônico>
## Herdado
<arquivo:linha> — [regra N] <defeito antigo ligado à mudança> (ou "nenhum")
## Componente compartilhado
<componente:linha> — <defeito do componente, não do uso> (ou "nenhum")
## Não verificado
<o que não deu para conferir, e por quê> (ou "nada")
```

Cite a regra pelo número. Na dúvida entre achado e gosto, não acuse: o canônico das telas manda, e ruído vira
"correção" errada.
