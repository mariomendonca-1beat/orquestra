# A fila de fila.jq no vocabulário do plugin 0.48.0 (acao, vez.papel, espera.cobranca.papel,
# espera.raizes[].tipo e estados em inglês; pares do scripts/lib/legacy-vocabulary.mjs do plugin).
# Uso: jq -n -f tests/fixtures/fila.jq | jq -f tests/fixtures/fila-en.jq
def EN: {implementar: "implement", atualizar: "update", abrir_par: "open_pair", self_review: "self_review",
  tratar_rodada: "handle_round", revisar: "review", publicar_hml: "release_staging", migrar_hml: "migrate_staging",
  acompanhar_hml: "follow_staging", validar: "validate", publicar_prod: "release_production",
  migrar_prod: "migrate_production", acompanhar_prod: "follow_production", fechar_ciclo: "close_cycle",
  corrigir: "fix", alerta: "alert", revisor: "maintainer", autor: "author", demanda: "change",
  ORDEM_QUEBRADA: "BROKEN_ORDER"};
def en: if type == "string" then (EN[.] // .) else . end;
map_values(.suasComOutros |= map(
  .acao |= en | .state |= en | .vez.papel |= en
  | .vez.texto = (if .vez.papel == "maintainer" then "a Maintainer's Turn" else "the Turn is yours" end)
  | if .espera.cobranca then .espera.cobranca.papel |= en else . end
  | .espera.raizes |= map(.tipo |= en)))
