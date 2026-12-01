# orq-plugin.sh — o plugin jaguar-plus instalado (escopo de usuário), para o orq falar o nome
# que funciona HOJE nesta máquina. Sourceado pelo orq e pelo orq-prs. Compatível com o bash 3.2.
#
# ADR 0019 do plugin: o prefixo dos comandos é o `name` do plugin.json (`jaguar-plus` até o
# 0.46.x, `jp` a partir do 0.47.0) e os subcomandos viram inglês no 0.47.0 (os antigos seguem
# como alias até o 0.48.0). O orq escreve `/jp:` na documentação e traduz na hora de usar.
#
#   plugin_ler           -> PLUGIN_PATH, PLUGIN_VERSAO, PLUGIN_PREFIXO, PLUGIN_INGLES (1 ou vazio)
#   plugin_cmd "/jp:x"   -> "/<prefixo>:x" (aceita também "/jaguar-plus:x"); outro texto passa igual
#
# Sem plugin legível: prefixo `jp` e inglês (o destino do ADR 0019).

PLUGIN_INGLES_DESDE="0.47.0"

plugin_ler() {
  local pj="${ORQ_PLUGINS_JSON:-$HOME/.claude/plugins/installed_plugins.json}" nome=""
  PLUGIN_PATH=""; PLUGIN_VERSAO=""; PLUGIN_PREFIXO="jp"; PLUGIN_INGLES=1
  [ -f "$pj" ] || return 0
  PLUGIN_PATH="$(jq -r '[.plugins["jaguar-plus@onebeat"][]? | select(.scope == "user") | .installPath][0] // empty' "$pj" 2>/dev/null || true)"
  [ -n "$PLUGIN_PATH" ] && [ -f "$PLUGIN_PATH/.claude-plugin/plugin.json" ] || { PLUGIN_PATH=""; return 0; }
  nome="$(jq -r '.name // empty' "$PLUGIN_PATH/.claude-plugin/plugin.json" 2>/dev/null || true)"
  PLUGIN_VERSAO="$(jq -r '.version // empty' "$PLUGIN_PATH/.claude-plugin/plugin.json" 2>/dev/null || true)"
  [ -z "$nome" ] || PLUGIN_PREFIXO="$nome"
  if [ -n "$PLUGIN_VERSAO" ] && ! jq -en --arg v "$PLUGIN_VERSAO" --arg m "$PLUGIN_INGLES_DESDE" \
      'def n: split(".") | map(tonumber? // 0); ($v | n) >= ($m | n)' >/dev/null 2>&1; then
    PLUGIN_INGLES=""
  fi
}

plugin_cmd() {
  case "$1" in
    /jp:*) printf '/%s:%s\n' "$PLUGIN_PREFIXO" "${1#/jp:}" ;;
    /jaguar-plus:*) printf '/%s:%s\n' "$PLUGIN_PREFIXO" "${1#/jaguar-plus:}" ;;
    *) printf '%s\n' "$1" ;;
  esac
}
