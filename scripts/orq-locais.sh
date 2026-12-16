# orq-locais.sh — o que só existe nos arquivos da demanda, para o quadro e o painel (mesmo dado nos dois):
# última mudança (historico), a nota do `orq nota`, o card do `orq card`, o teste em STG do `orq stg`,
# a marca do `orq segurar` e o resumo.md do líder. Sourced pelo orq-prs e pelo orq-painel (bash 3.2).

mtime() { stat -f %m "$1" 2>/dev/null || stat -c %Y "$1"; }

# locais_json <pasta-estado> <slug>... -> {slug: {mudou, nota, card, resumo, stg, segurada}} em stdout
locais_json() {
  local est="$1" s d ult mud nota nota_em card stg stg_em seg seg_em; shift
  for s in "$@"; do
    d="$est/$s"
    ult="$(tail -n1 "$d/historico" 2>/dev/null | cut -c1-19 || true)"
    mud="$( [ -n "$ult" ] && date -j -f "%Y-%m-%d %H:%M:%S" "$ult" +%s 2>/dev/null || date -d "$ult" +%s 2>/dev/null || echo null)"
    nota=""; nota_em=null
    if [ -s "$d/nota" ]; then nota="$(head -n1 "$d/nota")"; nota_em="$(mtime "$d/nota")"; fi
    card="$(head -n1 "$d/card" 2>/dev/null || true)"
    # o teste em STG do `orq stg` (resultado na 1ª linha, data na 2ª, resumo na 3ª; a hora vale pelo mtime)
    stg=""; stg_em=null
    if [ -s "$d/teste-stg" ]; then stg="$(head -n1 "$d/teste-stg")"; stg_em="$(mtime "$d/teste-stg")"; fi
    # o `orq segurar`: o arquivo existe (o motivo na 1ª linha, pode ser vazio)
    seg=""; seg_em=null
    if [ -f "$d/segurada" ]; then seg="$(head -n1 "$d/segurada")"; seg_em="$(mtime "$d/segurada")"; fi
    jq -nc --arg s "$s" --argjson m "${mud:-null}" --arg n "$nota" --argjson ne "$nota_em" --arg c "$card" \
      --arg st "$stg" --argjson se "$stg_em" --arg sg "$seg" --argjson sge "$seg_em" \
      --rawfile r "$( [ -f "$d/resumo.md" ] && echo "$d/resumo.md" || echo /dev/null)" --argjson tem "$( [ -f "$d/resumo.md" ] && echo true || echo false)" \
      '{slug: $s, mudou: $m, nota: (if $n == "" then null else {texto: $n, em: $ne} end),
        card: (if $c == "" then null else $c end), resumo: (if $tem then $r else null end),
        stg: (if $st == "" then null else {resultado: $st, em: $se} end),
        segurada: (if $sge == null then null else {motivo: $sg, em: $sge} end)}'
  done | jq -s 'map({key: .slug, value: .}) | from_entries'
}
