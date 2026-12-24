**Mapa do jaguar-beta.** Medido em 22/12/2026, `origin/master` @ `28fdab64c`. Antes de codar, leia a SKILL.md
(`.claude/skills/<nome>/SKILL.md`) de cada linha que casa com o que você vai tocar, e liste em `## Status` quais leu.
Ler é abrir o arquivo: não conte com o que você acha que ela diz. Se uma skill da tabela não existir mais
(`ls .claude/skills/`), diga em `## Pergunta` e siga com as que existem.

| Vou mexer em… | Leia |
|---|---|
| tabela de detalhe (linha a linha) | `main-table` (+ `additional_columns_detail` se tiver "Columns") |
| tabela resumo / roll-up acima da principal | `aggregated-table` |
| ordenar/filtrar coluna | `standard-table-filters` |
| cards de item, grade com scroll infinito | `cards`, `cards-execution-frame` |
| KPIs / números no topo | `stats-card-grid` |
| filtros rápidos / Business Objectives | `quick-filter-cards` |
| modal de filtros, dimensão nova de filtro | `dynamic-filters-modal`, `filter-json-contract` |
| filtro de tag | `adopt_tag_filter` (temporária: se já saiu, valem as duas da linha de cima) |
| presets salvos | `preset_filters` |
| lista de campos / condition builder | `field-catalog` |
| aprovar/rejeitar, Save vs Submit | `decision-save-submit-flow` (+ `bulk-update-batch` no backend) |
| export | `data-export`, `export-modal-config` |
| wizard / modal em passos | `wizard-modal` (+ `scope-select`, `wizard_parameter_change_log`) |
| botão de rodar/recalcular com polling | `screen-run-flow` |
| guia da tela (BookOpen) | `guide-modal` |
| número, moeda, data | `currency-locale-formatting` |
| tamanhos (cards, abas, modais, tooltips, dropdown) | `size-order` |
| rótulos, títulos | `title-case-audit` |
| comportamento só para um cliente, ou tela com pasta em `src/clients/*/<tela>/` | `client-customization` |
| query/entidade no warehouse | não há skill: leia `api/src/database/CLAUDE.md` |
| loading / skeleton | `page_skeleton_review` (rode no fim) |
| **tela nova, ou tela que ficou completa** | rode `checkup` com o nome da tela antes de declarar pronto (ela também cobra as skills de bloco) |
| **só se o spec pedir** | `checkup` com `--fundo` (auditoria com banco), `create_qa_plan` (publica fora do repo) |

A `checkup` sem argumento (fechamento da branch) você não roda: o `pr-open` a roda antes do commit.
