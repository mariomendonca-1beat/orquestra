**Mapa do jaguar-beta.** Antes de codar, leia a SKILL.md (`.claude/skills/<nome>/SKILL.md`) de cada linha que
casa com o que você vai tocar, e liste em `## Status` quais leu. Ler é abrir o arquivo: não conte com o que você
acha que ela diz. Se uma skill da tabela não existir mais (`ls .claude/skills/`), diga em `## Pergunta` e siga com
as que existem.

| Vou mexer em… | Leia |
|---|---|
| tabela de detalhe (linha a linha) | `main-table` (+ `additional_columns_detail` se tiver "Columns") |
| tabela resumo / roll-up acima da principal | `aggregated-table` |
| ordenar/filtrar coluna | `standard-table-filters` |
| cards de item, grade com scroll infinito | `cards`, `cards-execution-frame` |
| KPIs / números no topo | `stats-card-grid` |
| filtros rápidos / Business Objectives | `quick-filter-cards` |
| modal de filtros, dimensão nova de filtro | `dynamic-filters-modal`, `filter-json-contract` |
| presets salvos | `preset_filters` |
| lista de campos / condition builder | `field-catalog` |
| aprovar/rejeitar, Save vs Submit | `decision-save-submit-flow` (+ `bulk-update-batch` no backend) |
| export | `data-export`, `export-modal-config` |
| wizard / modal em passos | `wizard-modal` (+ `scope-select`, `wizard_parameter_change_log`) |
| botão de rodar/recalcular com polling | `screen-run-flow` |
| guia da tela (BookOpen) | `guide-modal` |
| número, moeda, data | `currency-locale-formatting` |
| rótulos, títulos | `title-case-audit` |
| query/entidade no warehouse | `db_migration_for_fe` |
| loading / skeleton | `page_skeleton_review` (rode no fim) |
| **tela nova, ou tela que ficou completa** | rode `page-checklist` antes de declarar pronto (ela também cobra as skills de bloco) |

A `closing-checkup` você não roda: o `pr-open` a roda no passo 0. `screen-checkup` e `create_qa_plan` só rodam se o
spec pedir.
