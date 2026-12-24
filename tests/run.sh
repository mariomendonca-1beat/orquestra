#!/usr/bin/env bash
# Testes do orq com um herdr falso e repos git temporários.  Uso: bash tests/run.sh
set -uo pipefail

AQUI="$(cd "$(dirname "$0")" && pwd)"
ORQ="$AQUI/../scripts/orq"
HOME_ORQ="$(cd "$AQUI/.." && pwd)"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT

export STUB_DIR="$T/stub" ORQ_HERDR="$AQUI/herdr-stub" ORQ_RAIZ="$T/raiz" ORQ_INTERVALO=1 ORQ_PAINEL=0
# nunca o plugin nem o GitHub de verdade: sem plugin instalado e sem poll do GitHub, salvo onde o teste liga
export ORQ_PLUGINS_JSON="$T/sem-plugin.json" ORQ_GITHUB_INTERVALO=0 ORQ_FILA_NODE="$AQUI/fila-stub"
unset ORQ_PAPEL ORQ_ESTADO
mkdir -p "$STUB_DIR" "$ORQ_RAIZ/.orquestra"
ESTADO="$ORQ_RAIZ/.orquestra/demandas"

falhas=0
ok()   { echo "  ✓ $1"; }
nok()  { echo "  ✗ $1"; falhas=$((falhas + 1)); }
deve_passar() { local d="$1"; shift; if out="$("$@" 2>&1)"; then ok "$d"; else nok "$d — $out"; fi; }
deve_falhar() { local d="$1" padrao="$2"; shift 2
  if out="$("$@" 2>&1)"; then nok "$d — passou e não devia"
  elif echo "$out" | grep -q "$padrao"; then ok "$d"
  else nok "$d — erro inesperado: $out"; fi; }
igual() { if [ "$2" = "$3" ]; then ok "$1"; else nok "$1 — esperado '$3', veio '$2'"; fi; }
status_stub() { # nome status
  sed -i '' -e "s/^$1 [a-z]* /$1 $2 /" "$STUB_DIR/agents" 2>/dev/null \
    || sed -i -e "s/^$1 [a-z]* /$1 $2 /" "$STUB_DIR/agents"; }

novo_repo() { # nome branch
  git init -q "$ORQ_RAIZ/$1"
  git -C "$ORQ_RAIZ/$1" -c user.email=t@t -c user.name=t commit -q --allow-empty -m init
  git -C "$ORQ_RAIZ/$1" branch "$2"
}

echo "brief da demanda" > "$T/brief.md"

echo "nova"
deve_falhar "slug inválido" "slug inválido" "$ORQ" nova "X_ruim" "$T/brief.md"
deve_passar "cria demanda" "$ORQ" nova pivot "$T/brief.md"
igual "fase inicial" "$(cat "$ESTADO/pivot/estado")" nova
grep -q "agent start lider-pivot --kind claude --pane w1:p1 .*--permission-mode auto" "$STUB_DIR/calls" \
  && ok "líder sobe em modo auto" || nok "líder sobe em modo auto"
grep -q "ORQ_PAPEL=lider" "$STUB_DIR/calls" && ok "workspace marca papel lider" || nok "papel lider"
grep -q "workspace create .*--label pivot --no-focus" "$STUB_DIR/calls" && ok "workspace rotulado só com o slug" || nok "workspace rotulado"
grep -q "workspace create .*--env DISABLE_AUTO_UPDATE=true" "$STUB_DIR/calls" && ok "workspace sem update do omz" || nok "omz env no workspace"
grep -q "pane report-metadata w1:p1 --source orq --agent claude --display-agent lider" "$STUB_DIR/calls" \
  && ok "líder exibido como lider na lista de agentes" || nok "display-agent do líder"
grep -q "Leia $ESTADO/pivot/.prompt-self-review.md" "$ESTADO/pivot/.prompt-lider.md" \
  && ok "líder aponta o self-review em subagent" || nok "self-review no prompt do líder"
[ -s "$ESTADO/pivot/.prompt-self-review.md" ] && ! grep -q "{{" "$ESTADO/pivot/.prompt-self-review.md" \
  && ok "self-review renderizado na demanda" || nok "self-review renderizado na demanda"
grep -q '`jp:branch-open`' "$ESTADO/pivot/.prompt-lider.md" && grep -q '"/jp:pr-open"' "$ESTADO/pivot/.prompt-lider.md" \
  && grep -q "devflow login" "$ESTADO/pivot/.prompt-lider.md" \
  && ok "sem plugin legível: prefixo /jp: e devflow login" || nok "prefixo padrão no prompt do líder"
[ -s "$HOME_ORQ/prompts/self-review.md" ] && ok "prompt do subagent de self-review existe" || nok "prompts/self-review.md"
[ -s "$ESTADO/pivot/.prompt-review-ui.md" ] \
  && ! grep -qE '\{\{(SLUG|ORQ|RAIZ|WORKTREES?|SELFREVIEW|REVIEWUI|JP|DEVFLOW_LOGIN|DEMANDA|REPO|BRANCH)\}\}' "$ESTADO/pivot/.prompt-review-ui.md" \
  && ok "passada de UI renderizada na demanda" || nok "passada de UI renderizada na demanda"
grep -q "Leia $ESTADO/pivot/.prompt-review-ui.md e siga. worktree=" "$ESTADO/pivot/.prompt-lider.md" \
  && ok "líder aponta a passada de UI em subagent" || nok "passada de UI no prompt do líder"
grep -q "pane rename w1:p1 pivot - lider" "$STUB_DIR/calls" && ok "pane do líder rotulada" || nok "pane do líder rotulada"
grep -q "agent prompt lider-pivot Leia o arquivo $ESTADO/pivot/.prompt-lider.md" "$STUB_DIR/calls" \
  && ok "líder recebe o template" || nok "líder recebe o template"
grep -q "worktree add --detach $ORQ_RAIZ/worktrees/<repo>-wt-pivot origin/HEAD" "$ESTADO/pivot/.prompt-lider.md" \
  && ok "prompt do líder põe a worktree em worktrees/" || nok "worktrees/ no prompt do líder"
grep -q '`jp:branch-open` com cwd \*\*nessa worktree\*\*' "$ESTADO/pivot/.prompt-lider.md" \
  && ! grep -q "com cwd naquele repo" "$ESTADO/pivot/.prompt-lider.md" \
  && ok "líder corta a branch na worktree, não no checkout principal (L13)" || nok "corte da branch no prompt do líder"
grep -q "{{" "$ESTADO/pivot/.prompt-lider.md" && nok "template sem placeholders" || ok "template sem placeholders"
grep -q "Leia $ESTADO/pivot/.prompt-mockup.md e siga. repo=" "$ESTADO/pivot/.prompt-lider.md" \
  && ok "líder despacha o mockup em subagent" || nok "mockup no prompt do líder"
E="$ESTADO/pivot/.prompt-espelho.md"
[ -s "$E" ] && ! grep -q "{{" "$E" && grep -q '`jp:pr-review`' "$E" \
  && ok "espelho renderizado na demanda" || nok "espelho renderizado na demanda"
grep -q "Nada do que você faz" "$E" && grep -q "é postado no PR" "$E" && grep -q "self-review novo" "$E" \
  && ok "espelho: só validação local, rastro é o self-review" || nok "princípio do espelho"
grep -q "Pare antes do passo 5" "$E" && grep -q "Não invoque as \`extensions\`" "$E" && grep -q "rascunho.sh" "$E" \
  && ok "espelho: sem passo 5, sem extensões, sem rascunho" || nok "guardas do espelho"
grep -q 'mktemp -d' "$E" && grep -q "também\*\* com o de PROD" "$E" && grep -q 'Não confie em "not touched"' "$E" \
  && tr '\n' ' ' < "$E" | grep -qE 'cópia +descartável' && ok "espelho: os 4 ajustes do ensaio" || nok "ajustes do ensaio no espelho"
grep -q "Leia $E e siga. worktree=$ORQ_RAIZ/worktrees/<repo>-wt-pivot PRs=<link HML> <link PROD> spec=$ESTADO/pivot/spec.md saida=$ESTADO/pivot/espelho-<repo>.md" "$ESTADO/pivot/.prompt-lider.md" \
  && ok "líder despacha o espelho em subagent" || nok "espelho no prompt do líder"
grep -q "Nada é postado no PR" "$ESTADO/pivot/.prompt-lider.md" && grep -q "rascunho.sh list --json" "$ESTADO/pivot/.prompt-lider.md" \
  && ok "líder: princípio e conferência do espelho" || nok "conferência do espelho no líder"
grep -q "$HOME_ORQ/prompts/mapa-skills/<repo>.md" "$ESTADO/pivot/.prompt-lider.md" \
  && ok "líder de um repo só aponta o mapa de skills" || nok "mapa no prompt do líder"
for m in "$HOME_ORQ"/prompts/mapa-skills/*.md; do
  head -n 1 "$m" | grep -qE 'Medido em [0-9]{2}/[0-9]{2}/[0-9]{4}, `origin/[a-z]+` @ `[0-9a-f]{7,}`' \
    && ok "mapa $(basename "$m" .md) diz a data e o commit medidos" || nok "medição no topo de $m"
done
grep -qE "page-checklist|closing-checkup|screen-checkup|db_migration_for_fe" "$HOME_ORQ"/prompts/mapa-skills/*.md \
  && nok "mapa cita skill removida" || ok "mapas sem as skills removidas"
deve_falhar "demanda duplicada" "já existe" "$ORQ" nova pivot "$T/brief.md"

echo "estado e gate"
deve_falhar "pular para aprovado" "inválida" "$ORQ" estado pivot aprovado
deve_passar "nova -> investigando" env ORQ_PAPEL=lider "$ORQ" estado pivot investigando
deve_falhar "spec-pronto sem spec" "exige" env ORQ_PAPEL=lider "$ORQ" estado pivot spec-pronto
echo "# spec" > "$ESTADO/pivot/spec.md"
deve_passar "-> spec-pronto" env ORQ_PAPEL=lider "$ORQ" estado pivot spec-pronto
deve_falhar "líder não se aprova" "só o orquestrador" env ORQ_PAPEL=lider "$ORQ" estado pivot aprovado
deve_falhar "devolver sem feedback" "feedback" "$ORQ" estado pivot investigando
deve_passar "devolver com feedback" "$ORQ" estado pivot investigando "trocar a coluna X"
grep -q "trocar a coluna X" "$ESTADO/pivot/brief.md" && ok "feedback anexado ao brief" || nok "feedback no brief"
env ORQ_PAPEL=lider "$ORQ" estado pivot spec-pronto >/dev/null
deve_passar "orquestrador aprova" "$ORQ" estado pivot aprovado

echo "dev"
novo_repo jaguar-plus-frontend feat/pivot
deve_falhar "dev antes de implementando" "implementando" env ORQ_PAPEL=lider "$ORQ" dev pivot jaguar-plus-frontend feat/pivot
env ORQ_PAPEL=lider "$ORQ" estado pivot implementando >/dev/null
deve_falhar "dev não cria dev" "dev não cria" env ORQ_PAPEL=dev "$ORQ" dev pivot jaguar-plus-frontend feat/pivot
deve_falhar "branch inexistente" "branch-open" env ORQ_PAPEL=lider "$ORQ" dev pivot jaguar-plus-frontend nao-existe
deve_passar "cria dev" env ORQ_PAPEL=lider "$ORQ" dev pivot jaguar-plus-frontend feat/pivot
[ -d "$ORQ_RAIZ/worktrees/jaguar-plus-frontend-wt-pivot" ] && ok "worktree criada" || nok "worktree criada"
igual "branch da worktree" "$(git -C "$ORQ_RAIZ/worktrees/jaguar-plus-frontend-wt-pivot" branch --show-current)" feat/pivot
grep -q "agent start dev-pivot-frontend" "$STUB_DIR/calls" && ok "nome curto do dev" || nok "nome curto do dev"
grep -q "pane split --pane w1:p1 --direction right" "$STUB_DIR/calls" && ok "1º dev à direita do líder" || nok "1º dev à direita"
[ -f "$ESTADO/pivot/jaguar-plus-frontend.md" ] && ok "canal do dev criado" || nok "canal do dev"
grep -q "pane rename w1:p[0-9]* pivot - dev frontend" "$STUB_DIR/calls" && ok "pane do dev rotulada" || nok "pane do dev rotulada"
grep -q "pane report-metadata w1:p[0-9]* --source orq --agent claude --display-agent dev frontend" "$STUB_DIR/calls" \
  && ok "dev exibido com o próprio nome na lista de agentes" || nok "display-agent do dev"
grep -q "pane split .*--env ORQ_PAPEL=dev .*--env DISABLE_AUTO_UPDATE=true" "$STUB_DIR/calls" && ok "pane do dev sem update do omz" || nok "omz env no split"
P="$ESTADO/pivot/.prompt-dev-jaguar-plus-frontend.md"
grep -q "{{" "$P" && nok "prompt do dev sem placeholders" || ok "prompt do dev sem placeholders"
grep -q "Leia $ESTADO/pivot/.prompt-self-review.md e siga. worktree=$ORQ_RAIZ/worktrees/jaguar-plus-frontend-wt-pivot" "$P" \
  && ok "dev despacha self-review em subagent" || nok "self-review no prompt do dev"
grep -q "Leia $ESTADO/pivot/.prompt-espelho.md e siga. worktree=$ORQ_RAIZ/worktrees/jaguar-plus-frontend-wt-pivot PRs=" "$P" \
  && grep -q "saida=$ESTADO/pivot/espelho-jaguar-plus-frontend.md" "$P" \
  && ok "dev despacha o espelho em subagent" || nok "espelho no prompt do dev"
tr '\n' ' ' < "$P" | grep -qE 'jaguar-plus`; senão, para o +passo 8' \
  && grep -q "sem\*\* outro espelho" "$P" && grep -q "branch --show-current" "$P" \
  && ok "dev: PRONTO vai ao espelho, sem laço de passadas" || nok "passo 8 do dev"
grep -q "linha do espelho" "$HOME_ORQ/skills/orquestrador/SKILL.md" \
  && ok "orquestrador exige a linha do espelho no pr-aberto" || nok "linha do espelho na SKILL"
CS="$(sed -n '/^## Aprovação do CS antes de PRD/,/^## Outros/p' "$HOME_ORQ/skills/orquestrador/SKILL.md" | tr '\n' ' ' | tr -s ' ')"
echo "$CS" | grep -q '"Validado em STG" não é "liberado para PRD"' && echo "$CS" | grep -q "Nunca presuma a exceção" \
  && echo "$CS" | grep -q 'nota <slug> "dd/mm: PRD liberado sem CS pelo usuário"' \
  && ok "orquestrador: PRD só com o CS ou a liberação do usuário" || nok "regra do CS na SKILL"
echo "$CS" | grep -q 'Aprovação do CS: <itens>' && echo "$CS" | grep -q "não merjar em PRD até o CS aprovar" \
  && echo "$CS" | grep -q "dep-met <linha> --env production" && echo "$CS" | grep -q "a aprovação \*\*não vale mais\*\*" \
  && ok "orquestrador: dependência do CS, baixa e rodada nova" || nok "dependência do CS na SKILL"
LD="$(tr '\n' ' ' < "$ESTADO/pivot/.prompt-lider.md" | tr -s ' ')"
echo "$LD" | grep -q '"pronto para PRD" sem a aprovação do CS ou a liberação explícita do humano' \
  && echo "$LD" | grep -q 'dependência de produção sem PR `Aprovação do CS: <itens>`' \
  && echo "$LD" | grep -q "a aprovação \*\*não vale mais\*\*" \
  && ok "líder: nada de pronto para PRD sem o CS" || nok "regra do CS no prompt do líder"
grep -q "Leia $ESTADO/pivot/.prompt-review-ui.md e siga. worktree=$ORQ_RAIZ/worktrees/jaguar-plus-frontend-wt-pivot" "$P" \
  && ok "dev despacha a passada de UI em subagent" || nok "passada de UI no prompt do dev"
grep -q "Mapa do jaguar-plus-frontend" "$P" && grep -q "jaguar-plus-screen-builder" "$P" \
  && ok "dev do plus-frontend recebe o mapa de skills do repo" || nok "mapa de skills no prompt do dev"
grep -q "MAPA_SKILLS" "$P" && nok "marcador do mapa sobrou" || ok "marcador do mapa some"
grep -q "FALTA COMPONENTE" "$P" && grep -q "mcp__jaguar-plus-ui__search" "$P" \
  && ok "dev consulta catálogo e lib antes de criar componente" || nok "lib primeiro no prompt do dev"
grep -q "não rode \`brainstorming\`" "$P" && ok "dev não roda brainstorming" || nok "guarda do brainstorming no dev"
[ -s "$ESTADO/pivot/.prompt-mockup.md" ] && ! grep -q "{{" "$ESTADO/pivot/.prompt-mockup.md" \
  && ok "mockup renderizado na demanda" || nok "mockup renderizado na demanda"
deve_falhar "dev duplicado" "já existe" env ORQ_PAPEL=lider "$ORQ" dev pivot jaguar-plus-frontend feat/pivot
novo_repo jaguar-plus feat/pivot
"$ORQ" dev pivot jaguar-plus feat/pivot >/dev/null 2>&1
grep -q "pane split --pane w1:p[0-9]* --direction down" "$STUB_DIR/calls" && ok "2º dev empilhado" || nok "2º dev empilhado"
grep -q "Mapa do" "$ESTADO/pivot/.prompt-dev-jaguar-plus.md" && nok "repo sem mapa não recebe mapa" || ok "repo sem mapa não recebe mapa"
grep -q "{{" "$ESTADO/pivot/.prompt-dev-jaguar-plus.md" && nok "prompt do dev sem mapa sem placeholders" || ok "prompt do dev sem mapa sem placeholders"

novo_repo jaguar-plus-ui feat/pivot
out="$(STUB_TRUST=1 "$ORQ" dev pivot jaguar-plus-ui feat/pivot 2>&1)"
echo "$out" | grep -q "confiei na worktree nova" && ok "dev confia na worktree nova" || nok "trust dev: $out"
grep -q "agent send-keys dev-pivot-ui down enter" "$STUB_DIR/calls" && ok "responde o diálogo com down+enter" || nok "teclas trust"
rm -rf "$ORQ_RAIZ/.orquestra/demandas/trust"
STUB_TRUST=1 "$ORQ" nova trust "$T/brief.md" >/dev/null 2>&1 && nok "líder não confia sozinho" || ok "líder não confia sozinho"
sed -i '' '/^dev-pivot-ui \|^lider-trust /d' "$STUB_DIR/agents" 2>/dev/null; rm -rf "$ESTADO/trust"
grep -v '^dev-pivot-ui ' "$STUB_DIR/agents" | grep -v '^lider-trust ' > "$STUB_DIR/a2"; mv "$STUB_DIR/a2" "$STUB_DIR/agents"
awk '$1!="dev-pivot-ui"' "$ESTADO/pivot/agentes" > "$T/ag"; mv "$T/ag" "$ESTADO/pivot/agentes"

echo "dev na worktree pronta (L13)"
cortar_wt() { # repo branch: como o líder, worktree destacada e a branch cortada nela
  git -C "$ORQ_RAIZ/$1" worktree add -q --detach "$ORQ_RAIZ/worktrees/$1-wt-pronta"
  git -C "$ORQ_RAIZ/worktrees/$1-wt-pronta" switch -q --no-track -c "$2"; }
sem_agente() { [ -z "$(cat "$ESTADO/pronta/agentes" | grep "^dev-" || true)" ] && ok "$1: nenhum dev registrado" || nok "$1: dev registrado"; }
"$ORQ" nova pronta "$T/brief.md" >/dev/null 2>&1; echo implementando > "$ESTADO/pronta/estado"
WP="$ORQ_RAIZ/worktrees/repo-a-wt-pronta"
novo_repo repo-a outra; novo_repo repo-b feat/pronta
principal="$(git -C "$ORQ_RAIZ/repo-a" branch --show-current)"
cortar_wt repo-a feat/pronta
echo sujo > "$WP/arq"
deve_falhar "worktree suja" "mudanças não commitadas" env ORQ_PAPEL=lider "$ORQ" dev pronta repo-a feat/pronta
[ "$(cat "$WP/arq")" = sujo ] && ok "worktree suja fica como estava" || nok "worktree suja mexida"; rm "$WP/arq"
deve_falhar "worktree noutra branch" "não em 'outra'" env ORQ_PAPEL=lider "$ORQ" dev pronta repo-a outra
igual "worktree segue na branch dela" "$(git -C "$WP" branch --show-current)" feat/pronta
git -C "$ORQ_RAIZ/repo-a" worktree add -q "$ORQ_RAIZ/worktrees/repo-b-wt-pronta" outra
deve_falhar "worktree de outro repo" "não é uma worktree de" env ORQ_PAPEL=lider "$ORQ" dev pronta repo-b feat/pronta
sem_agente "recusas"
deve_passar "dev sobe na worktree pronta" env ORQ_PAPEL=lider "$ORQ" dev pronta repo-a feat/pronta
grep -q "^dev-pronta-repo-a .* $WP\$" "$ESTADO/pronta/agentes" && ok "dev registrado na worktree pronta" || nok "worktree do dev: $(cat "$ESTADO/pronta/agentes")"
igual "checkout principal não muda" "$(git -C "$ORQ_RAIZ/repo-a" branch --show-current)" "$principal"
git -C "$ORQ_RAIZ/repo-a" worktree remove --force "$ORQ_RAIZ/worktrees/repo-b-wt-pronta"
git -C "$ORQ_RAIZ/repo-a" worktree remove --force "$WP"
grep -vE '^(lider|dev)-pronta' "$STUB_DIR/agents" > "$STUB_DIR/a2"; mv "$STUB_DIR/a2" "$STUB_DIR/agents"; rm -rf "$ESTADO/pronta"

echo "mapas de skills"
export ORQ_MAPAS="$T/mapas"; mkdir -p "$ORQ_MAPAS"
novo_repo repo-m outra
for s in skill-viva skill_viva2; do mkdir -p "$ORQ_RAIZ/repo-m/.claude/skills/$s"; echo x > "$ORQ_RAIZ/repo-m/.claude/skills/$s/SKILL.md"; done
git -C "$ORQ_RAIZ/repo-m" add -A; git -C "$ORQ_RAIZ/repo-m" -c user.email=t@t -c user.name=t commit -qm skills
printf 'Fora da tabela: `pr-open`.\n\n| Vou mexer em | Leia |\n|---|---|\n| `pasta` | `skill-viva` (+ `skill_viva2`), `api/CLAUDE.md` |\n' > "$ORQ_MAPAS/repo-m.md"
deve_falhar "sem origin/HEAD não passa por conferido" "não conferido" "$ORQ" mapas repo-m
git -C "$ORQ_RAIZ/repo-m" update-ref refs/remotes/origin/master HEAD
git -C "$ORQ_RAIZ/repo-m" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/master
deve_passar "mapa em dia" "$ORQ" mapas repo-m
# a pasta local ainda tem a skill: o que vale é o origin/HEAD
mkdir -p "$ORQ_RAIZ/repo-m/.claude/skills/skill-morta"
echo '| outra | `skill-morta` |' >> "$ORQ_MAPAS/repo-m.md"
deve_falhar "mapa que cita skill inexistente falha" "não existe em origin/HEAD: skill-morta\$" "$ORQ" mapas
deve_passar "repo sem mapa não é erro" "$ORQ" mapas repo-a
unset ORQ_MAPAS

echo "esperar"
deve_falhar "--max sem eventos" "nada relevante" "$ORQ" esperar --max 1
"$ORQ" esperar > "$T/ev" 2>&1 & pid=$!
sleep 1; status_stub dev-pivot-frontend blocked
wait $pid; grep -q "dev-pivot-frontend dev blocked" "$T/ev" && ok "global acorda com blocked" || nok "global blocked: $(cat "$T/ev")"
status_stub dev-pivot-frontend working
"$ORQ" esperar --max 1 >/dev/null 2>&1   # rebaseline
"$ORQ" esperar pivot > "$T/ev2" 2>&1 & pid=$!
sleep 1; status_stub dev-pivot-plus idle
# idle já era o estado inicial do plus no stub; forçamos working -> idle
status_stub dev-pivot-plus working; sleep 2; status_stub dev-pivot-plus idle
wait $pid; grep -q "dev-pivot-plus dev idle" "$T/ev2" && ok "líder acorda com dev idle" || nok "líder dev idle: $(cat "$T/ev2")"
sed -i '' '/^dev-pivot-plus /d' "$STUB_DIR/agents" 2>/dev/null || sed -i '/^dev-pivot-plus /d' "$STUB_DIR/agents"
"$ORQ" esperar --max 5 > "$T/ev3" 2>&1
grep -q "dev-pivot-plus dev morto" "$T/ev3" && ok "agente sumido vira morto" || nok "morto: $(cat "$T/ev3")"
"$ORQ" status | grep -q "dev-pivot-plus.*morto" && ok "status mostra morto" || nok "status morto"

echo "reviver"
deve_falhar "não revive vivo" "está vivo" "$ORQ" reviver pivot jaguar-plus-frontend
deve_passar "revive dev morto" "$ORQ" reviver pivot jaguar-plus
grep -q "RETOMADA" "$ESTADO/pivot/.prompt-dev-jaguar-plus.md.retomada" && ok "prompt de retomada" || nok "retomada"

echo "falar"
deve_passar "falar com vivo" "$ORQ" falar lider-pivot "oi"
deve_falhar "falar com inexistente" "NÃO reenvie" "$ORQ" falar fantasma "oi"

echo "plugin: prefixo e língua (ADR 0019)"
# plugin falso no escopo de usuário: hoje (jaguar-plus 0.46.2) e depois (jp 0.47.0)
plugin_falso() { # nome versão -> $T/plugins-<versão>.json
  local d="$T/plugin-$2"; mkdir -p "$d/.claude-plugin"
  jq -n --arg n "$1" --arg v "$2" '{name: $n, version: $v}' > "$d/.claude-plugin/plugin.json"
  jq -n --arg u "$d" '{plugins: {"jaguar-plus@onebeat": [{scope: "user", installPath: $u}]}}' > "$T/plugins-$2.json"; }
plugin_falso jaguar-plus 0.46.2; plugin_falso jp 0.47.0
ORQ_PLUGINS_JSON="$T/plugins-0.46.2.json" "$ORQ" falar lider-pivot "/jp:pr-open" >/dev/null 2>&1
grep -q "agent prompt lider-pivot /jaguar-plus:pr-open " "$STUB_DIR/calls" && ok "falar /jp: vira /jaguar-plus: no 0.46.2" || nok "falar no 0.46.2"
ORQ_PLUGINS_JSON="$T/plugins-0.47.0.json" "$ORQ" falar lider-pivot "/jaguar-plus:pr-open" >/dev/null 2>&1
grep -q "agent prompt lider-pivot /jp:pr-open " "$STUB_DIR/calls" && ok "falar /jaguar-plus: vira /jp: no 0.47.0" || nok "falar no 0.47.0"
ORQ_PLUGINS_JSON="$T/plugins-0.47.0.json" "$ORQ" falar lider-pivot "use /jp:flow depois" >/dev/null 2>&1
grep -q "agent prompt lider-pivot use /jp:flow depois " "$STUB_DIR/calls" && ok "falar só troca no começo da mensagem" || nok "falar no meio"
EPL="$T/estado-plugin"   # estado à parte: as demandas daqui não contam nos testes seguintes
ORQ_ESTADO="$EPL" ORQ_PLUGINS_JSON="$T/plugins-0.46.2.json" "$ORQ" nova plug46 "$T/brief.md" >/dev/null 2>&1
PL="$EPL/plug46/.prompt-lider.md"
grep -q '`jaguar-plus:branch-open`' "$PL" && grep -q '"/jaguar-plus:pr-open"' "$PL" && grep -q '`jaguar-plus:ledger`' "$PL" \
  && grep -q "devflow entrar" "$PL" && ! grep -q "jp:[a-z]" "$PL" \
  && ok "0.46.2: prompt do líder com /jaguar-plus: e devflow entrar" || nok "prompt do líder no 0.46.2"
grep -q '`jaguar-plus:pr-self-review`' "$EPL/plug46/.prompt-self-review.md" \
  && ok "0.46.2: self-review com jaguar-plus:pr-self-review" || nok "self-review no 0.46.2"
ORQ_ESTADO="$EPL" ORQ_PLUGINS_JSON="$T/plugins-0.47.0.json" "$ORQ" nova plug47 "$T/brief.md" >/dev/null 2>&1
PL="$EPL/plug47/.prompt-lider.md"
grep -q '`jp:branch-open`' "$PL" && grep -q "devflow login" "$PL" && ! grep -q "jaguar-plus:[a-z]" "$PL" \
  && ok "0.47.0: prompt do líder com /jp: e devflow login" || nok "prompt do líder no 0.47.0"

echo "pr-aberto e fechar"
deve_falhar "pr-aberto sem link" "links" env ORQ_PAPEL=lider "$ORQ" estado pivot pr-aberto "feito"
deve_passar "pr-aberto com link" env ORQ_PAPEL=lider "$ORQ" estado pivot pr-aberto "https://github.com/x/y/pull/1"
deve_falhar "regravar links sem link" "links" env ORQ_PAPEL=lider "$ORQ" estado pivot pr-aberto "mudou"
deve_passar "regrava links em pr-aberto" env ORQ_PAPEL=lider "$ORQ" estado pivot pr-aberto "https://github.com/x/y/pull/2"
igual "prs regravado" "$(cat "$ESTADO/pivot/prs")" "https://github.com/x/y/pull/2"
grep -q "pr-aberto -> pr-aberto | https://github.com/x/y/pull/2" "$ESTADO/pivot/historico" && ok "histórico da regravação" || nok "histórico regravação"
out="$("$ORQ" status pivot 2>&1)"; echo "$out" | grep -q "pr-aberto — https://github.com/x/y/pull/2" && ok "status mostra links novos" || nok "status links novos: $out"

echo "rotular"
out="$("$ORQ" rotular pivot 2>&1)"
echo "$out" | grep -q "rótulos reaplicados a 3 agente" && ok "rotula os agentes vivos" || nok "rotular: $out"
grep -q "workspace rename w1 pivot" "$STUB_DIR/calls" && ok "renomeia o workspace para o slug" || nok "workspace rename"
grep -q "pane report-metadata .*--display-agent dev plus" "$STUB_DIR/calls" && ok "rotular dá nome ao dev plus" || nok "rotular dev plus"
deve_falhar "rotular demanda inexistente" "não existe" "$ORQ" rotular fantasma
echo sujo > "$ORQ_RAIZ/worktrees/jaguar-plus-frontend-wt-pivot/arq"
out="$("$ORQ" fechar pivot 2>&1)"
echo "$out" | grep -q "mantida .*frontend-wt-pivot: tem mudanças" && ok "mantém worktree suja" || nok "worktree suja: $out"
echo "$out" | grep -q "mantida .*jaguar-plus-wt-pivot: branch sem upstream" && ok "mantém branch sem push" || nok "sem upstream: $out"
igual "fase final" "$(cat "$ESTADO/pivot/estado")" concluida
out="$("$ORQ" rotular 2>&1)"
echo "$out" | grep -q "a 0 agente" && ok "rotular ignora concluídas" || nok "rotular concluída: $out"

echo "worktree no caminho antigo"
# demanda criada antes de worktrees/: o caminho antigo está em `agentes` e fechar/reviver o seguem
"$ORQ" nova legado "$T/brief.md" >/dev/null 2>&1
git init -q --bare "$T/remoto.git"
novo_repo jaguar-beta feat/legado
git -C "$ORQ_RAIZ/jaguar-beta" remote add origin "$T/remoto.git"
git -C "$ORQ_RAIZ/jaguar-beta" push -q -u origin feat/legado 2>/dev/null
git -C "$ORQ_RAIZ/jaguar-beta" worktree add -q "$ORQ_RAIZ/jaguar-beta-wt-legado" feat/legado
echo "dev-legado-beta w1:p9 w1 dev jaguar-beta $ORQ_RAIZ/jaguar-beta-wt-legado" >> "$ESTADO/legado/agentes"
out="$("$ORQ" fechar legado 2>&1)"
echo "$out" | grep -q "removida $ORQ_RAIZ/jaguar-beta-wt-legado" && ok "fechar remove worktree pushada no caminho antigo" || nok "fechar legado: $out"
[ ! -e "$ORQ_RAIZ/jaguar-beta-wt-legado" ] && ok "worktree antiga removida do disco" || nok "worktree antiga ainda existe"

echo "subida protegida"
out="$(STUB_OMZ=1 "$ORQ" nova omz "$T/brief.md" 2>&1)"
echo "$out" | grep -q "respondi 'n' ao update do oh-my-zsh" && ok "destrava o prompt do omz e sobe" || nok "omz: $out"
grep -q "pane send-keys w[0-9]*:p1 n" "$STUB_DIR/calls" && grep -q "pane send-keys w[0-9]*:p1 ctrl+u" "$STUB_DIR/calls" \
  && ok "responde n e limpa a linha" || nok "teclas omz"
igual "duas tentativas de subida" "$(grep -c "agent start lider-omz" "$STUB_DIR/calls")" 2
grep -q "agent prompt lider-omz Leia o arquivo" "$STUB_DIR/calls" && ok "prompt entregue depois do omz" || nok "prompt pós-omz"
teclas_antes="$(grep -c "send-keys" "$STUB_DIR/calls")"
out="$(STUB_AUTOMODE=1 "$ORQ" nova am "$T/brief.md" 2>&1)" && nok "diálogo do auto mode devia falhar" || {
  echo "$out" | grep -q "setup do auto mode" && echo "$out" | grep -q "orq falar lider-am \"Leia o arquivo" \
    && ok "detecta o diálogo do auto mode e diz como seguir" || nok "auto mode: $out"; }
grep -q "agent prompt lider-am" "$STUB_DIR/calls" && nok "não entrega prompt com diálogo aberto" || ok "não entrega prompt com diálogo aberto"
igual "não responde o auto mode (nenhuma tecla enviada)" "$(grep -c "send-keys" "$STUB_DIR/calls")" "$teclas_antes"

echo "prs"
EP="$T/estado-prs"; FX="$T/fixtures"; mkdir -p "$EP" "$FX"
export GH_FIXTURES="$FX"
for r in jaguar-plus jaguar-beta outro unico; do jq -n -f "$AQUI/fixtures/prs.jq" | jq --arg r "$r" '.[$r]' > "$FX/$r.json"; done
mkdir -p "$ORQ_RAIZ/jaguar-plus/.claude/flow" "$ORQ_RAIZ/jaguar-beta/.claude/flow" "$ORQ_RAIZ/unico/.claude/flow"
echo '{"hml":null,"prod":"main","migracao_automatica":true,"migracao_paths":[]}' > "$ORQ_RAIZ/unico/.claude/flow/topology.json"
# jaguar-plus com as chaves em inglês do plugin 0.48 (o jaguar-beta segue em português): o quadro lê as duas
echo '{"staging":"staging","production":"production","automatic_migration":false,"migration_paths":["*.sql"],
  "migration_cmd":{"staging":"/deploy staging","production":"/deploy production"}}' > "$ORQ_RAIZ/jaguar-plus/.claude/flow/topology.json"
echo '{"hml":"staging","prod":"master","migracao_automatica":true,"migracao_paths":[]}' > "$ORQ_RAIZ/jaguar-beta/.claude/flow/topology.json"
dem() { # slug fase linha-do-prs...
  local s="$1" f="$2"; shift 2; mkdir -p "$EP/$s"; echo "$f" > "$EP/$s/estado"; printf '%s\n' "$@" > "$EP/$s/prs"; }
B=https://github.com/onebeatco/jaguar-beta/pull; P=https://github.com/onebeatco/jaguar-plus/pull
dem d-conflito pr-aberto "$B/10 (HML)" "$B/11 (PROD)"
dem d-ordem pr-aberto "$P/20" "$P/21"
dem d-ordem2 pr-aberto "$P/22" "$P/23"
dem d-semstg pr-aberto "$P/24"
dem d-behind pr-aberto "$B/61"
dem d-sumido pr-aberto "$B/999" "$B/64" "$P/34"
dem d-semprd pr-aberto "$B/62" "$B/63 (PROD fechado)"
dem d-unico pr-aberto "https://github.com/onebeatco/unico/pull/1" "https://github.com/onebeatco/unico/pull/2"
dem d-deploy pr-aberto "$P/30" "$P/31"
dem d-semval pr-aberto "$B/40" "$B/41" "$B/42"
dem d-prod pr-aberto "$P/32" "$P/33"
dem d-pronto pr-aberto "$B/50" "$B/51"
dem d-unknown implementando "$B/60"
dem d-semtopo pr-aberto "https://github.com/onebeatco/outro/pull/70"
dem d-feita concluida "$B/80"
dem d-refs pr-aberto "$B/90 (HML, substitui #99)" "$B/91" "$B/91 (repetido)"
mkdir -p "$EP/d-semprs"; echo spec-pronto > "$EP/d-semprs/estado"
prs() { env -u ORQ_HERDR -u HERDR_ENV ORQ_ESTADO="$EP" ORQ_PRS_ESPERAS="0 0" ORQ_PRS_ESPERA_UNKNOWN=0 \
  ORQ_GH="$AQUI/gh-stub" "$ORQ" prs --sem-fila "$@"; }
rm -f "$STUB_DIR"/gh-*
out="$(prs 2>&1)" && ok "prs roda fora do herdr" || nok "prs fora do herdr: $out"
igual "uma chamada completa por repo" "$(grep -c completa "$STUB_DIR/gh-calls")" 4
igual "UNKNOWN re-consulta só os abertos UNKNOWN" "$(grep leve "$STUB_DIR/gh-calls" | sort -u | tr '\n' '|')" "jaguar-beta leve 51 60 |jaguar-beta leve 60 |"
tem() { echo "$out" | grep -qF -- "$2" && ok "$1" || nok "$1 — não achei: $2"; }
nao() { echo "$out" | grep -qF -- "$2" && nok "$1 — achei: $2" || ok "$1"; }
tem "conflito" "⚠ jaguar-beta#11: em conflito com \`master\`"
tem "passo do conflito" "→ Próximo: jaguar-beta: resolver o conflito de #11"
tem "ordem quebrada já remediada" "⚠ jaguar-plus#21: ordem quebrada: PRD merjado antes de qualquer STG do repo (E-011); o STG entrou depois (20/10"
tem "remediada não bloqueia o passo" "pode fechar: \`orq fechar d-ordem\`"
tem "PRD merjado sem STG listado" "⚠ jaguar-plus#24: PRD merjado e nenhum STG do repo listado na demanda: ordem não verificada"
tem "STG aprovado mas BEHIND tem passo" "→ Próximo: jaguar-beta: STG #61 aprovado: merjar"
tem "STG merjado sem PRD vivo não é 'pode fechar'" "→ Próximo: jaguar-beta: validar em HML e registrar \`flow validate\`; nenhum PRD vivo listado na demanda"
nao "ambiente único sem alerta de STG" "unico#1: PRD merjado e nenhum STG"
tem "ambiente único: PRD aberto aguarda review" "→ Próximo: unico: PRD #2 aguarda review/merge"
tem "PR inexistente não derruba o relatório" "⚠ jaguar-beta#999: PR não encontrado no GitHub"
tem "PR com mais de 100 arquivos avisa onde a migração é manual" "ℹ jaguar-plus#34: mais de 100 arquivos"
nao "sem aviso de arquivos onde a migração é automática" "jaguar-beta#64: mais de 100"
tem "ordem quebrada pendente" "→ Próximo: jaguar-plus: ordem quebrada em #22: merjar o STG #23 e conferir o ambiente de HML (E-011)"
tem "sql merjado com deploy_hml anterior ao merge alerta" "⚠ jaguar-plus#30: merjado sem \`deploy_hml\`: migração não registrada como aplicada (\`/deploy staging\`)"
tem "passo do deploy" "→ Próximo: jaguar-plus: aplicar a migração: /deploy staging (#30)"
nao "deploy_hml posterior ao merge cala o alerta" "jaguar-plus#20: merjado sem"
tem "sql merjado em PRD com deploy_prod anterior ao merge alerta" "⚠ jaguar-plus#33: merjado sem \`deploy_prod\`: migração não registrada como aplicada (\`/deploy production\`)"
tem "base fora da topologia" "⚠ jaguar-beta#42: base \`develop\` não é a de HML nem a de PROD"
nao "topologia com chaves em inglês não acusa base errada" "jaguar-plus#20: base"
tem "PRD sem validado (antigo e de bot não contam)" "⚠ jaguar-beta#41: PRD aberto sem \`validado\`"
tem "passo validar" "validar em HML e registrar \`flow validate\`; depois merjar o PRD #41"
tem "UNKNOWN resolvido no retry" "| jaguar-beta | [#51](https://github.com/o/r/pull/51) | PRD | 🟡 aberto | BLOCKED (falta aprovação) |"
tem "pronto para merge" "→ Próximo: jaguar-beta: merjar o PRD #51 (validado em 22/10)"
tem "UNKNOWN persistente" "| STG | 🟡 aberto | calculando (UNKNOWN) |"
tem "sem topologia" "ℹ outro: topologia do flow ausente"
tem "referências sem URL" "(referências sem URL ignoradas: #99)"
tem "tudo merjado" "pode fechar: \`orq fechar d-refs\`"
igual "PR repetido no arquivo aparece uma vez" "$(echo "$out" | grep -c '\[#91\]')" 1
nao "concluída fica fora" "## d-feita"
nao "demanda sem prs fica fora" "## d-semprs"
tem "resumo" "**Agora:** 15 demanda(s) · 28 PRs · 16 merjados · 1 pronto(s) para merge · 1 com conflito · 2 alerta(s) de deploy"
tem "primeira execução" "sem execução anterior"
# no 0.46.2 (antes do ADR 0019) a dica usa o subcomando antigo; cópia do estado para não mexer no cache
cp -R "$EP" "$T/estado-prs-46"
o46="$(env -u ORQ_HERDR -u HERDR_ENV ORQ_ESTADO="$T/estado-prs-46" ORQ_PRS_ESPERAS="0 0" ORQ_PRS_ESPERA_UNKNOWN=0 \
  ORQ_GH="$AQUI/gh-stub" ORQ_PLUGINS_JSON="$T/plugins-0.46.2.json" "$ORQ" prs --sem-fila 2>&1)"
echo "$o46" | grep -qF "validar em HML e registrar \`flow validado\`; depois merjar o PRD #41" \
  && ok "passo validar no 0.46.2 usa o nome antigo" || nok "passo validar no 0.46.2: $o46"
out="$(prs --todas 2>&1)"; tem "--todas inclui concluída" "## d-feita — concluida"
out="$(prs d-semprs 2>&1)"; tem "slug sem prs" "Sem PRs com URL"
out="$(prs 2>&1)"; tem "segunda execução: nada mudou" "nada mudou"
jq '."11".state = "MERGED" | ."11".mergedAt = "2099-01-01T00:00:00Z" | ."11".mergedBy = {login: "rev"}' "$FX/jaguar-beta.json" > "$FX/x" && mv "$FX/x" "$FX/jaguar-beta.json"
cp "$EP/.prs-ultimo.json" "$T/cache-antes"
out="$(prs --json 2>&1)"
cmp -s "$EP/.prs-ultimo.json" "$T/cache-antes" && ok "--json não grava cache" || nok "--json gravou cache"
echo "$out" | jq -e '.demandas | length == 15' >/dev/null && ok "--json é JSON" || nok "--json: $out"
cp "$EP/.prs-ultimo.json" "$T/cache-antes"
out="$(prs d-ordem 2>&1)"
cmp -s "$EP/.prs-ultimo.json" "$T/cache-antes" && ok "execução com slug não avança o cache" || nok "slug gravou cache"
out="$(prs 2>&1)"; tem "merge novo desde a última execução" "jaguar-beta#11 merjado por @rev"
tem "conflito some com o merge" "[#11](https://github.com/o/r/pull/11) | PRD | ✅ merjado"
rm -f "$STUB_DIR"/gh-*
out="$(STUB_GH_FALHAS=1 prs d-conflito 2>&1)"; tem "502 com nova tentativa" "## d-conflito"
igual "duas chamadas no 502" "$(wc -l < "$STUB_DIR/gh-calls" | tr -d ' ')" 2
cp "$EP/.prs-ultimo.json" "$T/cache-antes"
out="$(STUB_GH_FALHA_REPO=outro prs 2>&1)"; tem "repo que não responde não derruba o resto" "⚠ outro: GitHub não respondeu"
cmp -s "$EP/.prs-ultimo.json" "$T/cache-antes" && ok "execução com repo em falha não avança o cache" || nok "falha gravou cache"
tem "o resto continua" "## d-ordem"
deve_falhar "slug inexistente" "não existe" prs fantasma
deve_falhar "outros comandos ainda exigem herdr" "herdr" env -u ORQ_HERDR -u HERDR_ENV "$ORQ" status

echo "painel"
# os testes do prs merjaram o #11; o painel parte das fixtures originais
for r in jaguar-plus jaguar-beta outro unico; do jq -n -f "$AQUI/fixtures/prs.jq" | jq --arg r "$r" '.[$r]' > "$FX/$r.json"; done
printf '## O que é\nX\n\n## O que foi feito\nIntro\n- item a\n- item `b`\n' > "$EP/d-semval/resumo.md"
printf '# Brief — Título do brief\n\nresto\n' > "$EP/d-conflito/brief.md"
printf '## O que é\nFiltro <script>alert(1)</script> quebrado\n\n## O que foi feito\nCorrigimos o `filtro`.\n' > "$EP/d-pronto/resumo.md"
printf '2026-11-01 10:00:00 nova\n2026-11-02 11:30:00 implementando -> pr-aberto | https://x/1\nhttps://x/2\n' > "$EP/d-pronto/historico"
painel() { env -u ORQ_HERDR -u HERDR_ENV ORQ_ESTADO="$EP" ORQ_PRS_ESPERAS="0 0" ORQ_PRS_ESPERA_UNKNOWN=0 \
  ORQ_GH="$AQUI/gh-stub" ORQ_PAINEL=1 "$ORQ" painel "$@"; }
rm -f "$STUB_DIR"/gh-*
out="$(painel 2>&1)" && ok "painel roda fora do herdr" || nok "painel: $out"
echo "$out" | grep -q "file://$EP/painel.html" && ok "imprime o caminho do índice" || nok "caminho: $out"
I="$EP/painel.html"; PC="$EP/d-conflito/resumo.html"; PP="$EP/d-pronto/resumo.html"
[ -s "$I" ] && [ -s "$PC" ] && [ -s "$EP/d-feita/resumo.html" ] && ok "índice e uma página por demanda" || nok "páginas não geradas"
contem() { grep -qF -- "$3" "$2" && ok "$1" || nok "$1 — não achei em $(basename "$(dirname "$2")")/$(basename "$2"): $3"; }
naocontem() { grep -qF -- "$3" "$2" && nok "$1 — achei: $3" || ok "$1"; }
externos="$(cat "$EP"/painel.html "$EP"/*/resumo.html | grep -oE '(src|href)="[^"]*"' | grep -E '"(https?:)?//' | grep -v 'https://github.com/' | grep -v '"http://127.0.0.1:' || true)"
igual "nenhum recurso externo além de links do GitHub" "$externos" ""
contem "card linka a página da demanda" "$I" 'href="d-conflito/resumo.html"'
contem "página volta ao índice" "$PC" 'href="../painel.html"'
contem "sem resumo.md cai no título do brief" "$PC" "Título do brief"
PV="$EP/d-semval/resumo.html"
contem "alerta na página da demanda" "$PV" "PRD aberto sem <code>validado</code>"
contem "conflito na página da demanda" "$PC" "⚠ CONFLITO"
contem "papel do PR" "$PC" '#11</a> <span class="fase">PRD</span>'
contem "arquivos agrupados por prefixo" "$PP" "db/functions/fn_x_*.sql</code> (4)"
contem "lista completa expansível" "$PP" "<li>db/functions/fn_x_c.sql</li>"
contem "pasta com até 2 arquivos lista o caminho" "$PP" "<code>src/app.ts</code>"
contem "resumo.md: o que foi feito" "$PP" "Corrigimos o <code>filtro</code>."
contem "texto escapado" "$PP" "Filtro &lt;script&gt;alert(1)&lt;/script&gt; quebrado"
naocontem "nada de script vindo do resumo" "$PP" "<script>alert"
contem "nota de várias linhas fica numa entrada só" "$PP" "https://x/1 · https://x/2"
contem "mudou em vem do histórico" "$PP" "mudou 02/11 11:30"
contem "concluídas recolhidas" "$I" 'Concluídas (1)'
grep -qw 80 "$STUB_DIR/gh-calls" && nok "concluída não vai ao GitHub" || ok "concluída não vai ao GitHub"
contem "hora da medição no topo" "$I" '<b id="atualizado">atualizado às '
contem "recarrega sozinha guardando a rolagem" "$I" "setInterval(()=>{if(!ocupado&&!document.hidden)recarregar()},150000)"
contem "guarda rolagem e filtro" "$I" "JSON.stringify({y:scrollY,q:q.value})"
contem "botão Atualizar agora" "$I" '<button id="atualizar" type="button">Atualizar agora</button>'
contem "sem servidor (file://) o botão mostra o comando" "$I" "if(location.protocol==='file:'){document.getElementById('sem-servidor').hidden=false;return}"
contem "e o comando está na página" "$I" 'Rode <code>orq painel</code> no terminal'
contem "servido: POST /atualizar e recarrega" "$I" "fetch('/atualizar',{method:'POST'})"
[ -s "$EP/.painel-quadro.json" ] && ok "guarda o recorte do quadro" || nok "sem .painel-quadro.json"
[ -s "$EP/.painel-prs.json" ] && ok "guarda a última leitura boa" || nok "sem .painel-prs.json"

contem "lista do resumo.md vira lista" "$EP/d-semval/resumo.html" "<p>Intro</p><ul><li>item a</li><li>item <code>b</code></li></ul>"
cp -R "$EP" "$T/ep-novo"; rm -f "$T/ep-novo/.painel-prs.json"
env -u ORQ_HERDR -u HERDR_ENV ORQ_ESTADO="$T/ep-novo" ORQ_PRS_ESPERAS="0 0" ORQ_PRS_ESPERA_UNKNOWN=0 STUB_GH_FALHA_REPO=jaguar-beta \
  ORQ_GH="$AQUI/gh-stub" "$ORQ" painel >/dev/null 2>&1
contem "repo em falha sem leitura anterior não finge leitura" "$T/ep-novo/d-semval/resumo.html" "sem leitura do GitHub"
echo concluida > "$T/ep-novo/d-semval/estado"
env -u ORQ_HERDR -u HERDR_ENV ORQ_ESTADO="$T/ep-novo" ORQ_GH="$AQUI/gh-stub" "$ORQ" painel --local >/dev/null 2>&1
cp -R "$EP" "$T/ep-concl"   # .painel-prs.json daqui tem d-conflito em CONFLITO
grep -q CONFLITO "$T/ep-concl/d-conflito/resumo.html" && ok "pré-condição: leitura guardada tem o conflito" || nok "pré-condição do conflito"
echo concluida > "$T/ep-concl/d-conflito/estado"
env -u ORQ_HERDR -u HERDR_ENV ORQ_ESTADO="$T/ep-concl" ORQ_GH="$AQUI/gh-stub" "$ORQ" painel --local >/dev/null 2>&1
naocontem "concluída não usa leitura antiga do GitHub" "$T/ep-concl/d-conflito/resumo.html" "CONFLITO"
printf '%s\n' "https://github.com/onebeatco/jaguar-beta/pull/12" > "$T/ep-concl/d-semval/prs"
env -u ORQ_HERDR -u HERDR_ENV ORQ_ESTADO="$T/ep-concl" ORQ_GH="$AQUI/gh-stub" "$ORQ" painel --local >/dev/null 2>&1
contem "links regravados invalidam a leitura guardada" "$T/ep-concl/d-semval/resumo.html" "não lido do GitHub"
echo '{"demandas":[1]}' > "$T/ep-concl/.painel-prs.json"; rm -f "$T/ep-concl/painel.html"
env -u ORQ_HERDR -u HERDR_ENV ORQ_ESTADO="$T/ep-concl" ORQ_GH="$AQUI/gh-stub" "$ORQ" painel --local >/dev/null 2>&1
[ -s "$T/ep-concl/painel.html" ] && ok "cache corrompido não trava o painel" || nok "cache corrompido travou o painel"
out="$(STUB_GH_FALHA_REPO=jaguar-beta painel 2>&1)" || nok "painel com repo fora: $out"
contem "aviso quando um repo não responde" "$I" "GitHub não respondeu para jaguar-beta"
contem "demanda do repo fora mantém a leitura anterior" "$PV" "PRD aberto sem <code>validado</code>"
contem "e avisa que é leitura anterior" "$PV" "O GitHub não respondeu na última leitura"

rm -f "$STUB_DIR"/gh-*; rm -f "$I"
env -u ORQ_HERDR -u HERDR_ENV ORQ_ESTADO="$EP" ORQ_GH="$AQUI/gh-stub" ORQ_PAINEL=1 "$ORQ" painel --local >/dev/null 2>&1
[ -s "$I" ] && [ ! -e "$STUB_DIR/gh-calls" ] && ok "--local não chama o GitHub" || nok "--local"
contem "--local usa a leitura guardada" "$PV" "PRD aberto sem <code>validado</code>"

rm -f "$I" "$STUB_DIR"/gh-*
out="$(env -u ORQ_HERDR -u HERDR_ENV ORQ_ESTADO="$EP" ORQ_PRS_ESPERAS="0 0" ORQ_PRS_ESPERA_UNKNOWN=0 \
  ORQ_GH="$AQUI/gh-stub" ORQ_PAINEL=1 "$ORQ" prs 2>&1)"
[ -s "$I" ] && ok "orq prs completo regrava o painel" || nok "orq prs não regravou o painel"
igual "sem chamada extra ao GitHub" "$(grep -c completa "$STUB_DIR/gh-calls")" 4

rm -f "$I" "$STUB_DIR"/gh-*; echo "spec" > "$EP/d-semprs/spec.md"
ORQ_ESTADO="$EP" ORQ_GH="$AQUI/gh-stub" "$ORQ" estado d-semprs investigando "ajuste" >/dev/null 2>&1
sleep 2; [ ! -e "$I" ] && ok "ORQ_PAINEL=0 não regrava" || nok "ORQ_PAINEL=0 regravou"
out="$(ORQ_ESTADO="$EP" ORQ_GH="$AQUI/gh-stub" ORQ_PAINEL=1 ORQ_PAPEL=lider "$ORQ" estado d-semprs spec-pronto 2>&1)"
echo "$out" | grep -q "aviso: falta .*d-semprs/resumo.md" && ok "avisa resumo.md ausente" || nok "aviso resumo: $out"
for i in 1 2 3 4 5 6 7 8 9 10; do [ -s "$I" ] && break; sleep 0.5; done
[ -s "$I" ] && ok "orq estado regrava o painel em segundo plano" || nok "estado não regravou"
[ ! -e "$STUB_DIR/gh-calls" ] && ok "estado não chama o GitHub" || nok "estado chamou o GitHub"

echo
echo "quadro (fila do flow)"
EQ="$T/estado-quadro"; FX2="$T/fixtures-quadro"; FF="$T/fila-fixtures"; mkdir -p "$EQ" "$FX2" "$FF"
# plugin falso: o de usuário (0.39.2) e um de projeto antigo, que não pode ser usado
for v in user:0.39.2 proj:0.20.1; do
  d="$T/plugin-${v%%:*}"; mkdir -p "$d/skills/flow/scripts" "$d/.claude-plugin"; : > "$d/skills/flow/scripts/flow-queue.mjs"
  jq -n --arg v "${v##*:}" '{name: "jaguar-plus", version: $v}' > "$d/.claude-plugin/plugin.json"
done
jq -n --arg u "$T/plugin-user" --arg p "$T/plugin-proj" '{plugins: {"jaguar-plus@onebeat": [
  {scope: "project", projectPath: "/x", installPath: $p, version: "0.20.1"},
  {scope: "user", installPath: $u, version: "0.39.2"}]}}' > "$T/plugins.json"
for r in jaguar-plus jaguar-beta jaguar-plus-frontend; do jq -n -f "$AQUI/fixtures/fila.jq" | jq --arg r "$r" '.[$r]' > "$FF/$r.json"; done
mkdir -p "$ORQ_RAIZ/jaguar-plus-frontend/.claude/flow"
echo '{"hml":"staging","prod":"master","migracao_automatica":true,"migracao_paths":[]}' > "$ORQ_RAIZ/jaguar-plus-frontend/.claude/flow/topology.json"

# repo git do patch-id: #330 = aprovado + merge da base (mesmo diff); #340 = aprovado + mudança nova
O="$T/origem-beta.git"; W="$T/w-beta"; git init -q --bare "$O"; git init -q "$W"
gw() { git -C "$W" -c user.email=t@t -c user.name=t "$@"; }
gw checkout -q -b staging; echo base > "$W/base.txt"; gw add .; gw commit -q -m c0
gw checkout -q -b f330; echo um > "$W/a.txt"; gw add .; gw commit -q -m c1; SHA330="$(gw rev-parse --short=8 HEAD)"
gw checkout -q staging; echo mais > "$W/b.txt"; gw add .; gw commit -q -m c2
gw checkout -q f330; gw merge -q --no-edit staging
gw checkout -q -b f340 staging~1; echo dois > "$W/c.txt"; gw add .; gw commit -q -m c3; SHA340="$(gw rev-parse --short=8 HEAD)"
echo tres > "$W/d.txt"; gw add .; gw commit -q -m c4
gw push -q "$O" staging f330:refs/pull/330/head f340:refs/pull/340/head
rm -rf "$ORQ_RAIZ/jaguar-beta/.git"; git init -q "$ORQ_RAIZ/jaguar-beta"; git -C "$ORQ_RAIZ/jaguar-beta" remote add origin "$O"

for r in jaguar-plus jaguar-beta jaguar-plus-frontend; do
  jq -n -f "$AQUI/fixtures/prs-quadro.jq" | jq --arg r "$r" '.[$r]' \
    | sed -e "s/__SHA330__/$SHA330/" -e "s/__SHA340__/$SHA340/" > "$FX2/$r.json"
done
P=https://github.com/onebeatco/jaguar-plus/pull; B=https://github.com/onebeatco/jaguar-beta/pull
F=https://github.com/onebeatco/jaguar-plus-frontend/pull
demq() { local s="$1" f="$2"; shift 2; mkdir -p "$EQ/$s"; echo "$f" > "$EQ/$s/estado"; : > "$EQ/$s/agentes"
  echo "2026-11-12 10:00:00 x -> $f" > "$EQ/$s/historico"; [ $# -eq 0 ] || printf '%s\n' "$@" > "$EQ/$s/prs"; }
demq q-prio pr-aberto "$P/200 [STG]" "$P/201" "$B/300" "$B/301"
demq q-val pr-aberto "$P/212" "$P/213" "$B/310" "$B/311"
demq q-stg pr-aberto "$P/220" "$P/221" "$B/320" "$B/321"
demq q-fechado pr-aberto "$P/230" "$P/231"
demq q-dep pr-aberto "$P/240" "$P/241"
demq q-teste pr-aberto "$P/250" "$P/251"
demq q-desat pr-aberto "$B/330" "$B/331" "$B/340" "$B/341"
demq q-front pr-aberto "$F/400 (só HML)" "$F/401" "$F/405" "$F/402" "$F/406" "$F/403" "$F/407"
demq q-spec spec-pronto
demq q-impl implementando
demq q-feita concluida "$P/230"
demq q-alheio pr-aberto "$B/351"   # o #350 (STG, do Igor) não está no arquivo: vem da fila
demq q-segue pr-aberto "$B/360" "$B/361"
demq q-revert pr-aberto "$F/400 (só HML; revert)" "$B/370" "$B/371"
printf '## O que é\nx\n\n## O que foi feito\nTela pronta.\n\n## Onde está\nEm STG; falta o merge do PRD pelo Guilherme.\n' > "$EQ/q-val/resumo.md"
printf '## O que é\nx\n\n## O que foi feito\nBanco pronto. O deploy de PRD é do Igor.\n' > "$EQ/q-dep/resumo.md"
echo "https://masteringflow.co/engineering/qa?plan=QA-56" > "$EQ/q-dep/card"

quadro() { env -u ORQ_HERDR -u HERDR_ENV ORQ_ESTADO="$EQ" ORQ_PRS_ESPERAS="0 0" ORQ_PRS_ESPERA_UNKNOWN=0 \
  ORQ_GH="$AQUI/gh-stub" GH_FIXTURES="$FX2" FILA_FIXTURES="${FILA_FIX:-$FF}" ORQ_PLUGINS_JSON="$T/plugins.json" "$ORQ" prs --quadro "$@"; }
rm -f "$STUB_DIR"/gh-* "$STUB_DIR/fila-calls"
out="$(quadro 2>&1)" && ok "quadro roda fora do herdr" || nok "quadro: $out"
[ -n "${QUADRO_DUMP:-}" ] && echo "$out" > "$QUADRO_DUMP"
# snapshot: da tabela ao fim (o título e a linha de abertura têm hora); QUADRO_DUMP=arq regrava a referência
igual "snapshot do quadro" "$(echo "$out" | sed 1,4d)" "$(cat "$AQUI/fixtures/quadro.esperado")"
# a linha da tabela da demanda, com os links [rótulo](url) reduzidos ao rótulo
linha() { echo "$out" | grep -E -- "^\| \[?$1[] ]" | sed -E 's/\[([^]]+)\]\([^)]+\)/\1/g'; }
tem_l() { linha "$2" | grep -qF -- "$3" && ok "$1" || nok "$1 — linha $2: $(linha "$2")"; }
nao_l() { linha "$2" | grep -qF -- "$3" && nok "$1 — linha $2: $(linha "$2")" || ok "$1"; }
igual "fila chamada uma vez por repo" "$(sort "$STUB_DIR/fila-calls" | awk '{print $1}' | tr '\n' ' ')" "jaguar-beta jaguar-plus jaguar-plus-frontend "
grep -q "plugin-user" "$STUB_DIR/fila-calls" && ! grep -q "plugin-proj" "$STUB_DIR/fila-calls" \
  && ok "usa o plugin do escopo de usuário, nunca o de projeto" || nok "caminho do plugin: $(cat "$STUB_DIR/fila-calls")"
tem "título com a hora da fila" "· fila do flow de"
tem "primeira execução" "Primeira consulta."
tem "cabeçalho da tabela" "| Demanda | Estado no fluxo | Com você? | O que fazer / quem |"
tem "PR como link curto" "[plus #200](https://github.com/o/r/pull/200)"
tem "demanda com card é link" "| [q-dep](https://masteringflow.co/engineering/qa?plan=QA-56) |"
tem_l "Espera: o beta não é 'merjar'" q-prio "beta #300 aprovado, ⏸ em Espera do plus #200 (HML)"
tem_l "o plus que segura recebe o review" q-prio "**Igor:** review plus #200"
nao_l "Espera não vira merjar" q-prio "merjar beta #300"
tem_l "PRD posterior antes do anterior em PRD é ⚠" q-val "⚠ **Guilherme:** merjar beta #311 (PRD) (só depois do plus aplicado em PRD)"
tem_l "conflito no PRD é ⚠" q-val "⚠ **Você:** resolver o conflito do beta #311 (PRD)"
tem_l "conflito no PRD: com você" q-val "| ✋ sim |"
tem_l "STG fora de ordem é só ℹ" q-stg "ℹ STG do beta pode entrar antes do plus"
tem_l "conflito no STG é só ℹ" q-stg "ℹ beta #320 (STG) em conflito"
nao_l "nada de STG gera ⚠" q-stg "⚠"
tem_l "com outros: diz quem" q-stg "| não — Igor, Guilherme |"
tem_l "fora da fila e merjado: ciclo fechado" q-fechado "| ✅ Tudo em PRD | — | Pode fechar (\`orq fechar q-fechado\`)"
tem_l "7b é ⚠ com o comando" q-dep "⚠ **Igor:** rodar \`/deploy production\` do plus #241"
tem_l "aprovação vale com patch-id igual" q-desat "ℹ aprovação do beta #330 vale: a head só trouxe merge da base"
nao_l "patch-id diferente: a aprovação não é dada como válida" q-desat "#340 vale"
[ -z "$(git -C "$ORQ_RAIZ/jaguar-beta" for-each-ref refs/orq)" ] && ok "refs/orq/* apagadas" || nok "sobrou ref em refs/orq"
tem_l "só HML por desenho" q-front "ℹ só HML por desenho: par incompleto esperado"
tem_l "só HML vira review do revisor" q-front "review plus-front (api+admin) #400"
tem_l "área: só bull" q-front "**CS:** validar plus-front (bull) #401 em HML"
tem_l "4 áreas: sem rótulo" q-front "review plus-front #402"
tem_l "lista truncada: sem rótulo" q-front "review plus-front #403"
nao "nunca 'bull' como nome do repo" "[bull #"
tem_l "spec-pronto sem prs" q-spec "| Spec pronto | ✋ sim | **Você:** aprovar ou ajustar o spec |"
tem_l "implementando com o líder" q-impl "| Implementando | não — Líder | **Líder:** implementando |"
nao "concluída fica fora" "q-feita"
tem_l "PR de outra pessoa: ⚠ ver" q-alheio "| ⚠ ver |"
tem_l "PR de outra pessoa: combinar com o autor" q-alheio "⚠ beta #350, PR de Igor: o flow aponta par aberto, self-review pendente para você — combinar com Igor"
nao_l "PR de outra pessoa: nunca 'Você: self-review'" q-alheio "**Você:**"
tem_l "Espera de outra demanda: nomeia a dona" q-segue "⏸ em Espera da q-val (beta #311) (PROD)"
tem_l "Espera de outra demanda: ninguém age nesta linha" q-segue "| não — espera q-val |"
nao_l "Espera de outra demanda: sem ⚠" q-segue "⚠"
tem_l "só HML por desenho não segura o PRD de outro repo" q-revert "**Guilherme:** merjar beta #371 (PRD)"
nao_l "só HML por desenho: sem 'só depois do'" q-revert "só depois do"
tem_l "só HML por desenho não puxa o Estado" q-revert "| ✅ Validado em STG |"
grep -q "Validado pelo CS" "$HOME_ORQ/scripts/orq-quadro.jq" && nok "quadro ainda diz Validado pelo CS" || ok "quadro não atribui o validado ao CS"
tem "padrão: sem recados" "**Resumão**"
nao "padrão: recados só com --recados" "**Recados prontos**"
nao "padrão: decisões só com --recados" "**Decisões pendentes suas**"
tem "resumão: Onde está" "- **q-val** — Em STG; falta o merge do PRD pelo Guilherme."
tem "resumão: última frase do O que foi feito" "- **q-dep** — O deploy de PRD é do Igor."
tem "resumão: sem resumo.md" "- **q-stg** — (sem resumo.md)"
ordem="$(echo "$out" | grep -E '^\| \[?q-' | sed -E 's/^\| \[?([a-z-]+).*/\1/' | tr '\n' ' ')"
case "$ordem" in "q-val q-alheio q-spec "*" q-impl q-fechado ") ok "ordem: com você → outros (perto de PRD primeiro) → pode fechar" ;; *) nok "ordem: $ordem" ;; esac
igual "resumão na ordem da tabela" "$(echo "$out" | grep -E '^- \*\*q-' | sed -E 's/^- \*\*([a-z-]+).*/\1/' | tr '\n' ' ')" "$ordem"
out="$(quadro --recados 2>&1)"
tem "--recados: recado com o que segura" "Review [plus #200](https://github.com/o/r/pull/200) (parado há 3 dias) (q-prio): segura o [beta #300](https://github.com/o/r/pull/300)"
tem "--recados: recado do só HML" "só HML por desenho (q-front)"
tem "--recados: conflito no PRD em decisões" "q-val: resolver o conflito do [beta #311](https://github.com/o/r/pull/311) (PRD)"
tem "--recados: spec-pronto em decisões" "q-spec: spec pronto esperando aprovação."
out="$(quadro 2>&1)"; tem_l "vez com outra pessoa há 3 dias: parado há" q-prio "review plus #200 (parado há 3 dias)"
nao_l "parada de 1 dia não aparece" q-val "parado há"
out="$(quadro 2>&1)"

echo "quadro: idempotência e cache"
rm -f "$STUB_DIR/fila-calls"; o1="$out"
out="$(quadro 2>&1)"
[ ! -s "$STUB_DIR/fila-calls" ] && ok "dentro do TTL não roda a fila" || nok "rodou a fila dentro do TTL"
igual "segunda execução igual (fora título e abertura)" "$(echo "$out" | sed '1,3d')" "$(echo "$o1" | sed '1,3d')"
tem "segunda execução: nada andou" "Nada andou desde"
out="$(ORQ_FILA_TTL_MIN=0 quadro 2>&1)"
igual "fora do TTL roda uma vez por repo" "$(wc -l < "$STUB_DIR/fila-calls" | tr -d ' ')" 3
rm -f "$STUB_DIR/fila-calls"
out="$(ORQ_FILA_TTL_MIN=0 quadro --rapido 2>&1)"
[ ! -s "$STUB_DIR/fila-calls" ] && ok "--rapido não roda a fila" || nok "--rapido rodou a fila"
tem_l "--rapido usa o cache" q-prio "⏸ em Espera do plus #200"
nao "cache velho sem falha: só no título, não na linha" "min atrás: cache velho"
out="$(env -u ORQ_HERDR -u HERDR_ENV ORQ_ESTADO="$EQ" "$ORQ" fila 2>&1)"; tem "orq fila mostra a idade" "jaguar-plus: cache de 0 min"

echo "quadro: vocabulário do plugin 0.48.0"
FFEN="$T/fila-fixtures-en"; mkdir -p "$FFEN"
for r in jaguar-plus jaguar-beta jaguar-plus-frontend; do
  jq -n -f "$AQUI/fixtures/fila.jq" | jq -f "$AQUI/fixtures/fila-en.jq" | jq --arg r "$r" '.[$r]' > "$FFEN/$r.json"; done
o_pt="$(ORQ_FILA_TTL_MIN=0 quadro 2>&1 | sed 1,3d)"
o_en="$(ORQ_FILA_TTL_MIN=0 FILA_FIX="$FFEN" quadro 2>&1 | sed 1,3d)"
igual "fila em inglês dá o mesmo quadro que a antiga" "$o_en" "$o_pt"
out="$(ORQ_FILA_TTL_MIN=0 FILA_FIX="$FFEN" quadro 2>&1)"
nao "inglês: validar nunca é Você" "**Você:** em homolog"
nao "inglês: liberar PRD nunca é Você" "**Você:** validado em homolog"
rm -f "$STUB_DIR/fila-calls"; cp "$T/plugin-user/.claude-plugin/plugin.json" "$T/pj048"
jq '.version = "0.48.0"' "$T/pj048" > "$T/plugin-user/.claude-plugin/plugin.json"
ORQ_FILA_TTL_MIN=0 quadro >/dev/null 2>&1
grep -q -- "--summary" "$STUB_DIR/fila-calls" && ! grep -q -- "--resumo" "$STUB_DIR/fila-calls" \
  && ok "plugin 0.48.0: fila com --summary" || nok "flag da fila na 0.48.0: $(cat "$STUB_DIR/fila-calls")"
cp "$T/pj048" "$T/plugin-user/.claude-plugin/plugin.json"; rm -f "$STUB_DIR/fila-calls"
ORQ_FILA_TTL_MIN=0 quadro >/dev/null 2>&1
grep -q -- "--resumo" "$STUB_DIR/fila-calls" && ok "plugin antigo: fila com --resumo" || nok "flag da fila antiga: $(cat "$STUB_DIR/fila-calls")"

echo "quadro: fallback"
fallback() { # descrição padrão-do-motivo env...
  local d="$1" pad="$2"; shift 2
  rm -rf "$EQ/.fila"
  out="$(env -u ORQ_HERDR -u HERDR_ENV ORQ_ESTADO="$EQ" \
    ORQ_PRS_ESPERAS="0 0" ORQ_PRS_ESPERA_UNKNOWN=0 ORQ_GH="$AQUI/gh-stub" GH_FIXTURES="$FX2" FILA_FIXTURES="$FF" \
    ORQ_PLUGINS_JSON="$T/plugins.json" ORQ_FILA_TIMEOUT=1 "$@" "$ORQ" prs --quadro 2>&1)"
  tem_l "$d: cai na heurística com ℹ" q-prio "ℹ fila do flow indisponível em plus — passo pela heurística do orq"
  out2="$(env -u ORQ_HERDR -u HERDR_ENV ORQ_ESTADO="$EQ" ORQ_PRS_ESPERAS="0 0" ORQ_PRS_ESPERA_UNKNOWN=0 ORQ_GH="$AQUI/gh-stub" \
    GH_FIXTURES="$FX2" FILA_FIXTURES="$FF" ORQ_PLUGINS_JSON="$T/plugins.json" ORQ_FILA_TIMEOUT=1 "$@" "$ORQ" prs q-prio 2>&1)"
  echo "$out2" | grep -q "fila do flow indisponível ($pad" && ok "$d: motivo no detalhe" || nok "$d: motivo — $(echo "$out2" | grep ℹ)"
}
fallback "plugin ausente" "plugin jaguar-plus não instalado" ORQ_PLUGINS_JSON="$T/nao-existe.json"
jq '.version = "0.30.1"' "$T/plugin-user/.claude-plugin/plugin.json" > "$T/x" && cp "$T/plugin-user/.claude-plugin/plugin.json" "$T/pj" && mv "$T/x" "$T/plugin-user/.claude-plugin/plugin.json"
fallback "versão abaixo da mínima" "plugin jaguar-plus 0.30.1 abaixo da mínima 0.39.2"
cp "$T/pj" "$T/plugin-user/.claude-plugin/plugin.json"
fallback "fila com rc≠0" "a fila saiu com rc=3" STUB_FILA_RC=3
fallback "timeout" "a fila passou de 1s" STUB_FILA_SLEEP=3
fallback "formato mudou" "formato da fila mudou" STUB_FILA_QUEBRADO=1
nao "heurística: rodapé avisa" "Situação e próximo passo vêm da fila"
quadro >/dev/null 2>&1   # cache bom
out="$(ORQ_FILA_TTL_MIN=0 STUB_FILA_RC=3 quadro 2>&1)"
tem_l "fila falhou com cache recente: usa o cache e diz" q-prio "ℹ fila de 0 min atrás: a fila saiu com rc=3"
tem_l "cache velho mantém o passo da fila" q-prio "⏸ em Espera do plus #200"

echo "dois marcadores no mesmo comentário"
out="$(env -u ORQ_HERDR -u HERDR_ENV ORQ_ESTADO="$EQ" ORQ_PRS_ESPERAS="0 0" ORQ_PRS_ESPERA_UNKNOWN=0 ORQ_GH="$AQUI/gh-stub" \
  GH_FIXTURES="$FX2" "$ORQ" prs q-fechado --json --sem-fila 2>&1)"
igual "deploy_hml + deploy_prod do mesmo comentário" "$(echo "$out" | jq -r '[.demandas[0].prs[] | select(.number == 231) | .eventos[].type] | join(" ")')" "deploy_hml deploy_prod"
igual "nenhum alerta de deploy no PRD" "$(echo "$out" | jq '[.demandas[0].repos[].alertas[] | select(.tipo == "deploy")] | length')" 0
igual "marcador quebrado ignorado sozinho" "$(echo "$out" | jq '[.demandas[0].prs[] | select(.number == 231) | .eventos[]] | length')" 2

echo "nota"
out="$(env -u ORQ_HERDR -u HERDR_ENV ORQ_ESTADO="$EQ" "$ORQ" nota q-fechado "CS: conferir filtros em PRD" 2>&1)"; tem "grava" "nota gravada"
out="$(quadro 2>&1)"; tem_l "aparece na célula com a data" q-fechado "📝 $(date +%d/%m) CS: conferir filtros em PRD"
nao_l "nota nova não é antiga" q-fechado "(antiga)"
touch -t 202611010000 "$EQ/q-fechado/nota"
out="$(quadro 2>&1)"; tem_l "nota anterior à última mudança é antiga" q-fechado "(antiga)"
env -u ORQ_HERDR -u HERDR_ENV ORQ_ESTADO="$EQ" "$ORQ" nota q-dep "decisão: esperar a janela de deploy" >/dev/null
out="$(quadro 2>&1)"; tem_l "nota 'decisão:' põe com você" q-dep "| ✋ sim |"
out="$(quadro --recados 2>&1)"; tem "nota 'decisão:' vira decisão com --recados" "q-dep: esperar a janela de deploy"
env -u ORQ_HERDR -u HERDR_ENV ORQ_ESTADO="$EQ" "$ORQ" nota q-dep "05/12: Deepak ainda não testou o QA-33 (0/33, última atividade 03/12) depois da mensagem de sexta 04/12 15h e mais um texto longo" >/dev/null
out="$(quadro 2>&1)"; tem_l "nota com data no texto usa a data dela" q-dep "📝 05/12 Deepak ainda não testou"
tem_l "nota longa cortada" q-dep "mensagem de…"
nao_l "nota inteira não entra" q-dep "texto longo"
env -u ORQ_HERDR -u HERDR_ENV ORQ_ESTADO="$EQ" "$ORQ" nota q-fechado - >/dev/null
[ ! -e "$EQ/q-fechado/nota" ] && ok "apaga" || nok "nota não apagada"
deve_falhar "nota sem texto" "uso" env -u ORQ_HERDR -u HERDR_ENV ORQ_ESTADO="$EQ" "$ORQ" nota q-fechado

echo "teste em STG (orq stg)"
ostg() { env -u ORQ_HERDR -u HERDR_ENV ORQ_ESTADO="$EQ" "$ORQ" stg "$@" 2>&1; }
out="$(quadro 2>&1)"; tem_l "estado 6 sem registro: pendente" q-teste "🧪 teste STG pendente"
nao_l "fora do estado 6 não mostra" q-val "🧪"
out="$(ostg q-teste)"; tem "sem registro" "q-teste: sem teste em STG registrado"
deve_falhar "prompt sem spec" "sem spec.md" env -u ORQ_HERDR -u HERDR_ENV ORQ_ESTADO="$EQ" "$ORQ" stg q-teste prompt
printf '# Spec\n\n## Objetivo\nobjetivo-x\n\n## Abordagem\nabordagem-secreta\n' > "$EQ/q-teste/spec.md"
deve_falhar "prompt sem critérios no spec" "Critérios de aceite" env -u ORQ_HERDR -u HERDR_ENV ORQ_ESTADO="$EQ" "$ORQ" stg q-teste prompt
printf '# Spec\n\n## Objetivo\nobjetivo-x\n\n## Critérios de aceite\n\n1. datas em DD/MM\n2. Store Name preenchido\n\n## Abordagem\nabordagem-secreta\n' > "$EQ/q-teste/spec.md"
out="$(ostg q-teste prompt --cliente "Renuar & Cia")"
tem "prompt traz os critérios" "1. datas em DD/MM"; tem "e o último critério" "2. Store Name preenchido"
nao "prompt não leva a abordagem" "abordagem-secreta"; nao "nem o objetivo" "objetivo-x"
tem "prompt traz os PRs" "- $P/250"; tem "prompt traz o cliente" "Cliente para o teste: Renuar & Cia"
tem "relatório termina com a aprovação do CS" "Aprovação do CS: pendente | feita (quem/quando) | dispensada pelo usuário (quando)"
tem "prompt traz a URL de STG" "https://app-staging.1beat.com.br"; nao "sem marcador sobrando" "{{"
out="$(ostg q-teste prompt)"; tem "sem cliente: não trocar" "não troque"
printf '# Spec\n\n## 4. Objetivo\nobjetivo-x\n\n## 5. Critérios de aceite (STG, cliente 150)\n\n1. numerado-um\n\n## 6. Abordagem\nabordagem-secreta\n' > "$EQ/q-teste/spec.md"
out="$(ostg q-teste prompt)"; tem "spec com seção numerada (L9)" "1. numerado-um"; nao "numerada: sem a abordagem" "abordagem-secreta"
printf '# Spec\n\n## Objetivo\nobjetivo-x\n\n## Critérios de aceite\n\n1. datas em DD/MM\n2. Store Name preenchido\n\n## Abordagem\nabordagem-secreta\n' > "$EQ/q-teste/spec.md"
deve_falhar "resultado sem resumo" "uso" env -u ORQ_HERDR -u HERDR_ENV ORQ_ESTADO="$EQ" "$ORQ" stg q-teste ok
deve_falhar "resultado inválido" "ação desconhecida" env -u ORQ_HERDR -u HERDR_ENV ORQ_ESTADO="$EQ" "$ORQ" stg q-teste talvez "x"
out="$(ostg q-teste ok "3/3 critérios")"; tem "grava" "teste em STG gravado (ok)"
igual "registro: resultado na 1ª linha" "$(head -n1 "$EQ/q-teste/teste-stg")" ok
grep -q "teste STG: ok | 3/3 critérios" "$EQ/q-teste/historico" && ok "vai ao histórico" || nok "histórico do teste STG"
out="$(quadro 2>&1)"; tem_l "ok aparece com a data" q-teste "🧪 teste STG ✅ $(date +%d/%m)"
ostg q-teste achados "datas em MM/DD" >/dev/null
out="$(quadro 2>&1)"; tem_l "achados aparece com ⚠" q-teste "🧪 teste STG ⚠ $(date +%d/%m)"
touch -t 202611010000 "$EQ/q-teste/teste-stg"
out="$(quadro 2>&1)"; tem_l "registro anterior ao merge de STG volta a pendente" q-teste "🧪 teste STG pendente"
ostg q-teste dispensado "usuário dispensou" >/dev/null
out="$(quadro 2>&1)"; tem_l "dispensado" q-teste "🧪 teste STG dispensado $(date +%d/%m)"

echo "card"
oc() { env -u ORQ_HERDR -u HERDR_ENV ORQ_ESTADO="$EQ" "$ORQ" card "$@" 2>&1; }
out="$(oc q-val)"; tem "sem card" "q-val: sem card"
out="$(oc q-val https://masteringflow.co/kanban?task=43ee91a4-8639-4aca-bc10-683edbadfd30)"; tem "grava kanban" "card gravado"
igual "mostra" "$(oc q-val)" "https://masteringflow.co/kanban?task=43ee91a4-8639-4aca-bc10-683edbadfd30"
out="$(oc q-desat https://masteringflow.co/engineering/qa?plan=QA-56)"; tem "grava QA plan" "card gravado"
deve_falhar "recusa url de fora" "fora do masteringflow" env -u ORQ_HERDR -u HERDR_ENV ORQ_ESTADO="$EQ" "$ORQ" card q-val https://example.com/x
deve_falhar "recusa demanda inexistente" "não existe" env -u ORQ_HERDR -u HERDR_ENV ORQ_ESTADO="$EQ" "$ORQ" card nao-tem https://masteringflow.co/engineering/qa?plan=QA-1
out="$(oc q-desat -)"; tem "apaga" "card apagado"; [ ! -e "$EQ/q-desat/card" ] && ok "arquivo apagado" || nok "card não apagado"

echo "painel = quadro (agrupado por dono da vez)"
pq() { env -u ORQ_HERDR -u HERDR_ENV ORQ_ESTADO="$EQ" ORQ_PRS_ESPERAS="0 0" ORQ_PRS_ESPERA_UNKNOWN=0 ORQ_GH="$AQUI/gh-stub" \
  GH_FIXTURES="$FX2" FILA_FIXTURES="$FF" ORQ_PLUGINS_JSON="$T/plugins.json" ORQ_PAINEL=1 "$ORQ" painel "$@"; }
IQ="$EQ/painel.html"
# a seção (id) em que a linha da demanda está: cada <article> numa linha; a <section> abre na linha do 1º
# (as concluídas, recolhidas no fim, não contam)
secao_de() { awk -v s="$1" '/^<details class="concl"/ { exit }
  { i = index($0, "href=\"" s "/resumo.html\""); p = (i ? substr($0, 1, i) : $0)
    while (match(p, /<section class="vez[^>]*id="vez-[^"]*"/)) { t = substr(p, RSTART, RLENGTH); sub(/.*id="/, "", t); sec = substr(t, 1, length(t) - 1); p = substr(p, RSTART + RLENGTH) }
    if (i) { print sec; exit } }' "$IQ"; }
linha_p() { grep -F "href=\"$1/resumo.html\"" "$IQ" | head -n1; }
estado_p() { linha_p "$1" | sed -nE 's/.*<span class="est [^"]*">([^<]*)<.*/\1/p'; }
oq="$(quadro 2>&1)"; out="$(pq 2>&1)" && ok "painel roda com a fila" || nok "painel: $out"
igual "spec pronto é com você" "$(secao_de q-spec)" vez-voce
igual "✋ sim fica com você" "$(secao_de q-val)" vez-voce
igual "⚠ ver (PR de outra pessoa) fica com você" "$(secao_de q-alheio)" vez-voce
igual "deploy do Igor fica com o Igor" "$(secao_de q-dep)" vez-pessoa-igor
igual "validar fica com o CS" "$(secao_de q-teste)" vez-cs
igual "vários donos: a seção do primeiro passo" "$(secao_de q-front)" vez-cs
linha_p q-front | grep -qF '<span class="dono outro">Guilherme</span>' && ok "os outros donos viram selo" || nok "selo: $(linha_p q-front)"
igual "implementando fica com os líderes" "$(secao_de q-impl)" vez-lider
igual "tudo em Espera vai para Seguradas" "$(secao_de q-segue)" vez-seg
igual "tudo em PRD vai para Podem fechar" "$(secao_de q-fechado)" vez-fechar
linha_p q-fechado | grep -qF "orq fechar q-fechado" && ok "pode fechar traz o comando" || nok "fechar: $(linha_p q-fechado)"
dif=""
for s in $(echo "$oq" | sed -nE 's/^\| (\[)?(q-[a-z]+).*/\2/p'); do
  eq="$(echo "$oq" | grep -E "^\| \[?$s[] ]" | head -n1 | cut -d'|' -f3 | sed 's/^ *//; s/ *$//')"
  [ "$(estado_p "$s")" = "$eq" ] || dif="$dif $s(painel '$(estado_p "$s")' × quadro '$eq')"
done
igual "estado no fluxo igual ao do quadro em todas as demandas" "$dif" ""
igual "uma linha por demanda" "$(grep -c '<article class="row' "$IQ")" "$(echo "$oq" | grep -cE '^\| \[?q-')"
grep -qF 'href="#vez-voce"><span>✋</span> Com você <b>3</b>' "$IQ" && ok "contador por dono com âncora" || nok "contador: $(grep -o '<nav class="cnts">.\{0,300\}' "$IQ")"
linha_p q-teste | grep -qF 'href="https://github.com/o/r/pull/250"' && ok "pílula linka o PR" || nok "link do PR: $(linha_p q-teste)"
linha_p q-teste | grep -qF '<b>STG</b> #250 <i>merjado</i>' && ok "pílula com papel e situação" || nok "pílula: $(linha_p q-teste)"
linha_p q-dep | grep -qF 'href="https://masteringflow.co/engineering/qa?plan=QA-56"' && ok "link do card" || nok "card: $(linha_p q-dep)"
linha_p q-val | grep -q 'class="row alerta"' && ok "risco de PRD pinta a linha" || nok "alerta: $(linha_p q-val)"
grep -qF 'rodar <code>/deploy production</code>' "$EQ/q-dep/resumo.html" && ok "página da demanda: o próximo passo do quadro" || nok "detalhe q-dep"
externos="$(cat "$IQ" | grep -oE '(src|href)="[^"]*"' | grep -E '"(https?:)?//' | grep -vE 'https://(github\.com|masteringflow\.co)/|"http://127\.0\.0\.1:' || true)"
igual "nada externo além de GitHub e card" "$externos" ""

echo "segurar"
os() { env -u ORQ_HERDR -u HERDR_ENV ORQ_ESTADO="$EQ" ORQ_PAINEL=0 "$ORQ" segurar "$@" 2>&1; }
out="$(os q-desat "esperando o cliente")"; tem "segura" "q-desat: segurada (esperando o cliente)"
igual "grava o motivo" "$(cat "$EQ/q-desat/segurada")" "esperando o cliente"
rm -f "$STUB_DIR"/gh-*; pq --local >/dev/null 2>&1
igual "segurada vai para Seguradas" "$(secao_de q-desat)" vez-seg
linha_p q-desat | grep -qF "⏸ segurada: esperando o cliente" && ok "linha mostra o motivo" || nok "motivo: $(linha_p q-desat)"
[ ! -e "$STUB_DIR/gh-calls" ] && ok "--local não chama o GitHub" || nok "--local chamou o GitHub"
out="$(quadro 2>&1)"; tem_l "quadro marca a segurada" q-desat "⏸ segurada: esperando o cliente"
out="$(os q-desat -)"; tem "solta" "q-desat: solta"
[ ! -e "$EQ/q-desat/segurada" ] && ok "arquivo apagado" || nok "segurada não apagada"
pq --local >/dev/null 2>&1; igual "solta volta ao dono da vez" "$(secao_de q-desat)" vez-pessoa-guilherme
out="$(os q-desat)"; tem "sem motivo também segura" "q-desat: segurada"
pq --local >/dev/null 2>&1; igual "sem motivo: Seguradas" "$(secao_de q-desat)" vez-seg
os q-desat - >/dev/null
deve_falhar "segurar demanda inexistente" "não existe" env -u ORQ_HERDR -u HERDR_ENV ORQ_ESTADO="$EQ" "$ORQ" segurar nao-tem
echo concluida > "$EQ/q-impl/estado"; pq --local >/dev/null 2>&1
igual "--local tira a concluída do quadro" "$(secao_de q-impl)" ""
grep '^<details class="concl"' "$IQ" | grep -qF 'href="q-impl/resumo.html"' && ok "e a põe nas concluídas" || nok "concluídas"
echo implementando > "$EQ/q-impl/estado"

echo "painel: lock da leitura completa"
rm -f "$STUB_DIR"/gh-*
sleep 60 & dono=$!
mkdir "$EQ/.painel.lock"; echo "$dono" > "$EQ/.painel.lock/pid"
out="$(pq --se-livre 2>&1)"; tem "--se-livre com lock vivo: não lê" "já há uma leitura completa rodando (pid $dono)"
[ ! -e "$STUB_DIR/gh-calls" ] && ok "e não chama o GitHub" || nok "--se-livre chamou o GitHub"
out="$(pq --local 2>&1)" && [ ! -e "$STUB_DIR/gh-calls" ] && ok "--local não usa o lock" || nok "--local com lock: $out"
( pq > "$T/espera.out" 2>&1; echo fim >> "$T/espera.out" ) & esp=$!
sleep 2; [ ! -e "$STUB_DIR/gh-calls" ] && ok "a segunda leitura espera o lock" || nok "leu com o lock ocupado"
kill "$dono" 2>/dev/null; wait "$dono" 2>/dev/null
wait "$esp"; grep -q fim "$T/espera.out" && [ -e "$STUB_DIR/gh-calls" ] && ok "dono morto: o lock é descartado e a leitura roda" || nok "espera: $(cat "$T/espera.out")"
[ ! -e "$EQ/.painel.lock" ] && ok "lock solto ao fim" || nok "lock ficou"
rm -f "$STUB_DIR"/gh-*
# duas de verdade: a primeira presa no lock por um GitHub lento; a segunda (--se-livre) desiste
cat > "$T/gh-lento" <<EOS
#!/usr/bin/env bash
sleep 2; exec "$AQUI/gh-stub" "\$@"
EOS
chmod +x "$T/gh-lento"
( env -u ORQ_HERDR -u HERDR_ENV ORQ_ESTADO="$EQ" ORQ_PRS_ESPERAS="0 0" ORQ_PRS_ESPERA_UNKNOWN=0 ORQ_GH="$T/gh-lento" \
  GH_FIXTURES="$FX2" FILA_FIXTURES="$FF" ORQ_PLUGINS_JSON="$T/plugins.json" "$ORQ" painel >/dev/null 2>&1 & )
for i in $(seq 1 20); do [ -e "$EQ/.painel.lock/pid" ] && break; sleep 0.2; done
out="$(pq --se-livre 2>&1)"; tem "duas ao mesmo tempo: a segunda (--se-livre) desiste" "já há uma leitura completa rodando"
for i in $(seq 1 60); do [ -e "$EQ/.painel.lock" ] || break; sleep 0.5; done
n1="$(grep -c completa "$STUB_DIR/gh-calls")"; rm -f "$STUB_DIR"/gh-*; pq >/dev/null 2>&1
igual "só a primeira leu o GitHub" "$n1" "$(grep -c completa "$STUB_DIR/gh-calls")"

echo "painel: esperar regrava em segundo plano"
rm -f "$IQ" "$EQ/.snap-global"; ORQ_ESTADO="$EQ" "$ORQ" esperar --max 1 >/dev/null 2>&1   # base
echo pr-aberto > "$EQ/q-impl/estado"
out="$(ORQ_ESTADO="$EQ" ORQ_PAINEL=1 ORQ_GH="$AQUI/gh-stub" GH_FIXTURES="$FX2" FILA_FIXTURES="$FF" ORQ_PRS_ESPERAS="0 0" \
  ORQ_PRS_ESPERA_UNKNOWN=0 ORQ_PLUGINS_JSON="$T/plugins.json" "$ORQ" esperar --max 5 2>&1)"
tem "esperar devolve a fase nova" "q-impl pr-aberto"
for i in $(seq 1 40); do [ -s "$IQ" ] && [ ! -e "$EQ/.painel.lock" ] && break; sleep 0.5; done
[ -s "$IQ" ] && ok "fase nova regrava o painel com leitura completa" || nok "esperar não regravou o painel"
echo implementando > "$EQ/q-impl/estado"; ORQ_ESTADO="$EQ" "$ORQ" esperar --max 1 >/dev/null 2>&1
rm -f "$IQ"; ORQ_ESTADO="$EQ" ORQ_PAINEL=1 "$ORQ" esperar --max 1 >/dev/null 2>&1; sleep 1
[ ! -e "$IQ" ] && ok "sem evento, não regrava" || nok "regravou sem evento"

echo "painel: refresh periódico no esperar"
PEM="$EQ/.painel-completo.em"
[ -s "$PEM" ] && ok "leitura completa grava a hora em .painel-completo.em" || nok "sem .painel-completo.em"
# esperar global de 1 s com tudo falso; $1.. = env extra. Devolve a saída em $out.
pe() { out="$(env ORQ_ESTADO="$EQ" ORQ_PAINEL=1 ORQ_GH="$AQUI/gh-stub" GH_FIXTURES="$FX2" FILA_FIXTURES="$FF" \
  ORQ_PRS_ESPERAS="0 0" ORQ_PRS_ESPERA_UNKNOWN=0 ORQ_PLUGINS_JSON="$T/plugins.json" "$@" "$ORQ" esperar --max 1 2>&1)"; }
# regravou? espera a leitura em segundo plano terminar (até 20 s); sem leitura, olha 2 s
regravou() { local i
  for i in $(seq 1 40); do [ -s "$IQ" ] && [ ! -e "$EQ/.painel.lock" ] && return 0; sleep 0.5; done; return 1; }
nao_regravou() { sleep 2; [ ! -e "$IQ" ] && [ ! -e "$STUB_DIR/gh-calls" ]; }
limpa() { rm -f "$IQ" "$STUB_DIR"/gh-*; }
ha() { echo $(( $(date +%s) - $1 )); }   # epoch de N segundos atrás

limpa; ha 960 > "$PEM"; pe
regravou && ok "16 min sem leitura e sem evento: regrava" || nok "não regravou com o intervalo vencido"
[ -e "$STUB_DIR/gh-calls" ] && ok "e com leitura completa (GitHub)" || nok "regravou sem ler o GitHub"
tem "e o esperar fica calado (sem evento)" "nada relevante mudou em 1s"
echo "$out" | grep -q EVENTOS && nok "refresh periódico virou evento: $out" || ok "refresh periódico não acorda o orquestrador"
[ $(( $(date +%s) - $(cat "$PEM") )) -lt 60 ] && ok "a hora da leitura avança" || nok "hora não avançou: $(cat "$PEM")"
limpa; pe
nao_regravou && ok "relançar logo depois não lê de novo" || nok "relançar leu de novo"
limpa; ha 840 > "$PEM"; pe
nao_regravou && ok "14 min: ainda não regrava" || nok "regravou antes do intervalo"
limpa; ha 960 > "$PEM"; pe ORQ_PAINEL_MIN=0
nao_regravou && ok "ORQ_PAINEL_MIN=0 desliga o periódico" || nok "ORQ_PAINEL_MIN=0 regravou"
limpa; ha 960 > "$PEM"; pe ORQ_PAINEL=0
nao_regravou && ok "ORQ_PAINEL=0 desliga tudo" || nok "ORQ_PAINEL=0 regravou"
limpa; ha 180 > "$PEM"; pe ORQ_PAINEL_MIN=2
regravou && ok "ORQ_PAINEL_MIN=2: 3 min regrava" || nok "ORQ_PAINEL_MIN=2 não regravou com 3 min"
limpa; ha 60 > "$PEM"; pe ORQ_PAINEL_MIN=2
nao_regravou && ok "ORQ_PAINEL_MIN=2: 1 min não regrava" || nok "ORQ_PAINEL_MIN=2 regravou com 1 min"
limpa; ha 840 > "$PEM"; pe ORQ_PAINEL_MIN=abc
nao_regravou && ok "ORQ_PAINEL_MIN inválido vale 15" || nok "ORQ_PAINEL_MIN inválido regravou com 14 min"
limpa; ha 300 > "$PEM"; pe ORQ_PAINEL_MIN=08
nao_regravou && ok "ORQ_PAINEL_MIN=08: 5 min não regrava" || nok "ORQ_PAINEL_MIN=08 com 5 min regravou ($out)"
tem "e o esperar não morre com 08" "nada relevante mudou em 1s"
limpa; ha 540 > "$PEM"; pe ORQ_PAINEL_MIN=08
regravou && ok "ORQ_PAINEL_MIN=08 é 8 min (não octal): 9 min regrava" || nok "ORQ_PAINEL_MIN=08 com 9 min não regravou ($out)"
limpa; echo 09 > "$PEM"; pe
regravou && ok "hora '09' (corrompida) conta como antiga, sem erro" || nok "hora 09: $out"
limpa; echo lixo > "$PEM"; pe
regravou && ok "hora ilegível conta como vencida" || nok "hora ilegível não regravou"
limpa; echo $(( $(date +%s) + 3600 )) > "$PEM"; pe
regravou && ok "hora no futuro conta como vencida" || nok "hora no futuro não regravou"
limpa; rm -f "$PEM"; pe
regravou && ok "sem arquivo de hora: regrava" || nok "sem arquivo de hora não regravou"
# evento continua regravando na hora, dentro do intervalo e com o periódico desligado
limpa; date +%s > "$PEM"; echo pr-aberto > "$EQ/q-impl/estado"; pe ORQ_PAINEL_MIN=0
tem "fase nova ainda vira evento" "q-impl pr-aberto"
regravou && ok "fase nova regrava na hora, com o periódico desligado" || nok "fase nova não regravou"
echo implementando > "$EQ/q-impl/estado"; ORQ_ESTADO="$EQ" "$ORQ" esperar --max 1 >/dev/null 2>&1
# evento só de agente (que sozinho não regrava) com o intervalo vencido: devolve o evento e regrava
echo "lider-q-impl w9:p1 w9 lider - -" >> "$EQ/q-impl/agentes"; echo "lider-q-impl working w9:p1" >> "$STUB_DIR/agents"
ORQ_ESTADO="$EQ" "$ORQ" esperar --max 1 >/dev/null 2>&1   # base com o líder trabalhando
status_stub lider-q-impl idle
limpa; date +%s > "$PEM"; pe
tem "líder idle vira evento" "lider-q-impl lider idle"
nao_regravou && ok "evento só de agente dentro do intervalo não regrava" || nok "evento de agente regravou"
status_stub lider-q-impl working; ORQ_ESTADO="$EQ" "$ORQ" esperar --max 1 >/dev/null 2>&1; status_stub lider-q-impl idle
limpa; ha 960 > "$PEM"; pe
tem "líder idle com o intervalo vencido: devolve o evento" "lider-q-impl lider idle"
regravou && ok "e regrava o painel" || nok "evento de agente com intervalo vencido não regravou"
sed -i '' '/^lider-q-impl /d' "$EQ/q-impl/agentes" "$STUB_DIR/agents" 2>/dev/null || sed -i '/^lider-q-impl /d' "$EQ/q-impl/agentes" "$STUB_DIR/agents"
ORQ_ESTADO="$EQ" "$ORQ" esperar --max 1 >/dev/null 2>&1; limpa

echo "painel --servir"
PORTA=$(( 20000 + $$ % 20000 ))
srv() { env -u ORQ_HERDR -u HERDR_ENV ORQ_ESTADO="$EQ" ORQ_PRS_ESPERAS="0 0" ORQ_PRS_ESPERA_UNKNOWN=0 ORQ_GH="$AQUI/gh-stub" \
  GH_FIXTURES="$FX2" FILA_FIXTURES="$FF" ORQ_PLUGINS_JSON="$T/plugins.json" "$ORQ" painel --servir "$@"; }
deve_falhar "porta inválida" "porta" srv --porta 80
( srv --porta "$PORTA" > "$T/srv.out" 2>&1 & echo $! > "$T/srv.pid" )   # subshell: sem aviso de job ao matar
U="http://127.0.0.1:$PORTA"
for i in $(seq 1 40); do curl -s -o /dev/null "$U/" && break; sleep 0.25; done
grep -q "painel em http://127.0.0.1:$PORTA/" "$T/srv.out" && ok "anuncia o endereço local" || nok "srv: $(cat "$T/srv.out")"
cod() { curl -s -o /dev/null -w '%{http_code}' "$@"; }
igual "serve o índice" "$(cod "$U/")" 200
curl -s "$U/" | grep -q '<button id="atualizar"' && ok "o índice servido tem o botão" || nok "índice servido"
igual "serve a página da demanda" "$(cod "$U/q-dep/resumo.html")" 200
igual "não serve arquivo interno" "$(cod "$U/.painel-quadro.json")" 404
igual "não serve estado da demanda" "$(cod "$U/q-dep/estado")" 404
igual "não sai da pasta" "$(cod --path-as-is "$U/../../etc/passwd")" 404
igual "não sai da pasta (codificado)" "$(cod "$U/q-dep/%2e%2e%2f%2e%2e%2fx.md")" 404
igual "Host de fora: recusa (DNS rebinding)" "$(cod -H "Host: evil.example:$PORTA" "$U/")" 403
igual "POST de outra origem: recusa" "$(cod -X POST -H "Origin: https://evil.example" "$U/atualizar")" 403
igual "POST em outro caminho: 404" "$(cod -X POST "$U/x")" 404
rm -f "$STUB_DIR"/gh-* "$IQ"
out="$(curl -s -X POST -H "Origin: $U" "$U/atualizar")"
echo "$out" | jq -e '.ok == true' >/dev/null && ok "POST /atualizar roda a leitura e responde ao fim" || nok "atualizar: $out"
[ -s "$IQ" ] && [ -e "$STUB_DIR/gh-calls" ] && ok "e regravou com leitura completa" || nok "atualizar não leu"
if command -v lsof >/dev/null; then
  esc="$(lsof -nP -a -p "$(pgrep -f "orq-servir.py --estado $EQ" | head -1)" -iTCP -sTCP:LISTEN 2>/dev/null | awk 'NR>1 {print $9}' | sort -u)"
  igual "escuta só em 127.0.0.1" "$esc" "127.0.0.1:$PORTA"
fi
igual "sem bind em 0.0.0.0 no código" "$(grep -n '0\.0\.0\.0' "$AQUI/../scripts/orq-servir.py" | grep -v 'nunca')" ""
grep -qE '^HOST = "127\.0\.0\.1"' "$AQUI/../scripts/orq-servir.py" && ! grep -q -- '--host' "$AQUI/../scripts/orq-servir.py" \
  && ok "host fixo, sem opção para trocar" || nok "host do servidor"
srv --porta "$PORTA" > "$T/srv2.out" 2>&1; grep -q "não consegui abrir 127.0.0.1:$PORTA" "$T/srv2.out" && ok "porta ocupada: avisa" || nok "porta ocupada: $(cat "$T/srv2.out")"
kill "$(cat "$T/srv.pid")" 2>/dev/null; pkill -f "orq-servir.py --estado $EQ" 2>/dev/null || true

echo "github no esperar"
ogh() { env ORQ_ESTADO="$EQ" ORQ_RAIZ="$ORQ_RAIZ" ORQ_PRS_ESPERAS="0 0" ORQ_PRS_ESPERA_UNKNOWN=0 ORQ_GH="$AQUI/gh-stub" \
  GH_FIXTURES="$FX2" "$@" "$AQUI/../scripts/orq-github"; }
rm -f "$EQ/.github-visto.json"
out="$(ogh 2>&1)"; igual "primeira rodada só grava a base" "$out" ""
[ -s "$EQ/.github-visto.json" ] && ok "estado visto persistido" || nok "sem .github-visto.json"
jq '."200".reviews.nodes = [{state: "CHANGES_REQUESTED", submittedAt: "2026-11-13T15:00:00Z", author: {login: "guilhermesjlender-1beat"}}]
  | ."200".comments.nodes += [{createdAt: "2026-11-13T15:01:00Z", author: {login: "igormeloonebeat", __typename: "User"}, body: "olha isso"}]
  | ."221".state = "OPEN" | ."221".mergeStateStatus = "DIRTY" | ."221".mergeable = "CONFLICTING"' "$FX2/jaguar-plus.json" > "$T/x" && mv "$T/x" "$FX2/jaguar-plus.json"
out="$(ogh 2>&1)"
tem "review do GitHub vira linha github" "github  q-prio  jaguar-plus#200  review @guilhermesjlender-1beat"
tem "comentário de revisor sem marcador" "github  q-prio  jaguar-plus#200  comentário @igormeloonebeat"
tem "conflito novo" "github  q-stg  jaguar-plus#221  conflito"
igual "uma linha por evento" "$(echo "$out" | grep -c '^github')" 3
out="$(ogh 2>&1)"; igual "rodada seguinte sem mudança: nada" "$out" ""
jq '."300".state = "MERGED" | ."300".mergedAt = "2026-11-13T16:00:00Z" | ."300".mergedBy = {login: "guilhermesjlender-1beat"}' \
  "$FX2/jaguar-beta.json" > "$T/x" && mv "$T/x" "$FX2/jaguar-beta.json"
out="$(ogh STUB_GH_FALHA_REPO=jaguar-beta 2>&1)"; igual "repo em falha não avisa" "$(echo "$out" | grep -c '^github')" 0
out="$(ogh 2>&1)"; tem "e não perde o evento na próxima" "github  q-prio  jaguar-beta#300  merjado @guilhermesjlender-1beat"
out="$(ogh 2>&1)"; igual "sem repetir" "$out" ""

# integração: o esperar global acorda com a linha github (o poll roda em segundo plano)
jq '."201".comments.nodes += [{createdAt: "2026-11-13T17:00:00Z", author: {login: "igormeloonebeat", __typename: "User"},
  body: "<!-- flow:event {\"type\":\"aprovado\",\"at\":\"2026-11-13T17:00:00Z\",\"actor\":\"igormeloonebeat\"} -->"}]' \
  "$FX2/jaguar-plus.json" > "$T/x" && mv "$T/x" "$FX2/jaguar-plus.json"
rm -f "$EQ/.github-poll.em" "$EQ/.snap-global"
out="$(ORQ_ESTADO="$EQ" ORQ_GITHUB_INTERVALO=1 ORQ_GH="$AQUI/gh-stub" GH_FIXTURES="$FX2" ORQ_PRS_ESPERAS="0 0" \
  ORQ_PRS_ESPERA_UNKNOWN=0 ORQ_PLUGINS_JSON="$T/nao-existe.json" "$ORQ" esperar --max 15 2>&1)"
tem "esperar acorda com github" "github  q-prio  jaguar-plus#201  aprovado @igormeloonebeat"
sleep 1; [ -e "$EQ/.fila/jaguar-plus.invalido" ] && ok "evento invalida o cache da fila do repo" || nok "fila não invalidada"
[ ! -e "$EQ/.fila/jaguar-beta.invalido" ] && ok "e só do repo do evento" || nok "invalidou repo sem evento"

echo "plugin-diario"
# tudo falso: claude, osascript, launchctl, plugin instalado e marketplace
PD="$T/pd"; PR="$PD/raiz"; PE="$PD/estado"; PM="$PD/mkt"; SC="$PD/stub"; PJD="$PD/plugins.json"
mkt() { # nome versão
  mkdir -p "$PM/.claude-plugin"; jq -n --arg n "$1" --arg v "$2" '{name: $n, version: $v}' > "$PM/.claude-plugin/plugin.json"; }
pd_reset() { # versão-instalada
  rm -rf "$PD"; mkdir -p "$PR/jaguar-beta" "$PR/jaguar-plus" "$PR/jaguar-plus-wt-velha" "$PE" "$SC" "$PD/inst/.claude-plugin"
  jq -n --arg v "$1" '{name: "jaguar-plus", version: $v}' > "$PD/inst/.claude-plugin/plugin.json"
  jq -n --arg v "$1" --arg ip "$PD/inst" --arg r "$PR" '{plugins: {"jaguar-plus@onebeat": [
    {scope: "user", installPath: $ip, version: $v},
    {scope: "project", projectPath: "\($r)/jaguar-beta", installPath: $ip, version: $v},
    {scope: "project", projectPath: "\($r)/jaguar-plus", installPath: $ip, version: $v},
    {scope: "project", projectPath: "\($r)/jaguar-plus-frontend", installPath: $ip, version: $v},
    {scope: "project", projectPath: "\($r)/jaguar-plus-wt-velha", installPath: $ip, version: "0.41.0"}]}}' > "$PJD"
  mkt jaguar-plus "$1"
  printf '%s\n' '# Changelog' '' '- **0.47.1** · 2026-12-03 · #177 — fix: depois' '- **0.47.0** · 2026-12-02 · #176 — feat: prefixo /jp' \
    '- **0.46.3** · 2026-12-02 · #175 — fix: pequeno' '- **0.46.2** · 2026-12-01 · #174 — docs: atual' '- **0.46.1** · 2026-11-30 · #172 — fix: velho' > "$PM/CHANGELOG.md"; }
pa() { env ORQ_RAIZ="$PR" ORQ_ESTADO="$PE" ORQ_CLAUDE="$AQUI/claude-stub" ORQ_NOTIFICAR="$AQUI/notificar-stub" \
  ORQ_PLUGINS_JSON="$PJD" ORQ_MARKETPLACE_DIR="$PM" STUB_CLAUDE_DIR="$SC" ORQ_QUADRO_CMD="$AQUI/quadro-stub" "$@" \
  "$HOME_ORQ/scripts/orq-plugin-atualizar"; }
porq() { env -u ORQ_HERDR -u HERDR_ENV ORQ_RAIZ="$PR" ORQ_ESTADO="$PE" ORQ_PLUGINS_JSON="$PJD" ORQ_MARKETPLACE_DIR="$PM" \
  STUB_CLAUDE_DIR="$SC" ORQ_CLAUDE="$AQUI/claude-stub" ORQ_NOTIFICAR="$AQUI/notificar-stub" \
  ORQ_LAUNCHCTL="$AQUI/launchctl-stub" ORQ_LAUNCHAGENTS="$PD/LaunchAgents" "$ORQ" "$@"; }
vu() { jq -r '.plugins["jaguar-plus@onebeat"][] | select(.scope == "user") | .version' "$PJD"; }
vp() { jq -r --arg d "$PR/$1" '.plugins["jaguar-plus@onebeat"][] | select(.projectPath == $d) | .version' "$PJD"; }
nunca_y() { grep -Eq -- '(^| )(-y|--yes|--accept-command)( |$)' "$SC/calls" && nok "nenhuma chamada com -y/--accept-command" || ok "nenhuma chamada com -y/--accept-command"; }

# 1. sem novidade
pd_reset 0.46.2
pa >/dev/null 2>&1; igual "sem novidade: sai 0" "$?" 0
grep -q "marketplace update onebeat --json" "$SC/calls" && ok "atualiza o marketplace" || nok "marketplace update"
grep -q "plugin update" "$SC/calls" && nok "sem novidade não roda update" || ok "sem novidade não roda update"
[ ! -e "$SC/notificacoes" ] && ok "sem novidade não notifica" || nok "notificou sem novidade"
[ ! -e "$PE/.plugin-atualizado" ] && ok "sem evento" || nok "evento sem novidade"
grep -q "em dia 0.46.2" "$PE/.plugin-diario/ultima-checagem" && ok "registra a última checagem" || nok "ultima-checagem"
out="$(porq plugin-diario status 2>&1)"; tem "status mostra a checagem" "última checagem: "; tem "status: não instalado" "não instalado"

# 2. com novidade (0.46.2 -> 0.46.3, mesmo nome)
pd_reset 0.46.2; mkt jaguar-plus 0.46.3
pa >/dev/null 2>&1; igual "com novidade: sai 0" "$?" 0
igual "user atualizado" "$(vu)" 0.46.3
igual "jaguar-beta atualizado" "$(vp jaguar-beta)" 0.46.3
igual "jaguar-plus atualizado" "$(vp jaguar-plus)" 0.46.3
igual "worktree antiga não é tocada" "$(vp jaguar-plus-wt-velha)" 0.41.0
grep -q "^$PR/jaguar-plus | plugin update jaguar-plus@onebeat --scope project --json" "$SC/calls" \
  && ok "update de projeto roda de dentro da pasta" || nok "cwd do update de projeto"
igual "um update por escopo/projeto existente" "$(grep -c 'plugin update' "$SC/calls")" 3
grep -q "jaguar-plus-frontend: pasta não existe, pulado" "$PE/.plugin-diario/log" && ok "pasta inexistente pulada e logada" || nok "pasta inexistente"
nunca_y
grep -q 'display notification "jaguar-plus 0.46.2 → 0.46.3: reinicie as sessões" with title "orquestra"' "$SC/notificacoes" \
  && ok "notifica X → Y" || nok "notificação: $(cat "$SC/notificacoes" 2>/dev/null)"
head -n1 "$PE/.plugin-atualizado" | grep -q "^plugin  atualizado 0.46.2 -> 0.46.3 (reiniciar sessões)$" && ok "evento gravado" || nok "evento: $(cat "$PE/.plugin-atualizado")"
igual "recorte do changelog: só (antiga, nova]" "$(grep -c '^        - \*\*' "$PE/.plugin-atualizado")" 1
grep -q "#175" "$PE/.plugin-atualizado" && ok "recorte traz a 0.46.3" || nok "recorte 0.46.3"
out="$(ORQ_HERDR="$AQUI/herdr-stub" ORQ_RAIZ="$PR" ORQ_ESTADO="$PE" "$ORQ" status 2>&1)"; tem "orq status mostra a atualização não vista" "plugin jaguar-plus — atualizado 0.46.2 -> 0.46.3 (reiniciar sessões) (não visto pelo esperar)"
out="$(env -u ORQ_HERDR HERDR_ENV=1 ORQ_HERDR="$AQUI/herdr-stub" ORQ_RAIZ="$PR" ORQ_ESTADO="$PE" ORQ_PLUGINS_JSON="$PJD" "$ORQ" esperar --max 5 2>&1)"
tem "esperar global acorda com o plugin" "plugin  atualizado 0.46.2 -> 0.46.3 (reiniciar sessões)"
tem "e traz o changelog" "- **0.46.3** · 2026-12-02 · #175 — fix: pequeno"
tem "quadro diferente depois do update vira evento (L5)" "plugin  quadro mudou depois do update: $PE/.plugin-diario/quadro-0.46.2-0.46.3.diff"
grep -q "vez com o plugin 0.46.3" "$PE/.plugin-diario/quadro-0.46.2-0.46.3.diff" && ok "diff do quadro gravado" || nok "diff do quadro"
igual "fila relida antes e depois" "$(grep -c '^fila --atualizar' "$SC/quadro-calls")" 2
[ ! -e "$PE/.plugin-atualizado" ] && ok "evento consumido" || nok "evento não consumido"
out="$(ORQ_HERDR="$AQUI/herdr-stub" ORQ_RAIZ="$PR" ORQ_ESTADO="$PE" "$ORQ" status 2>&1)"; tem "status depois: última checagem" "plugin jaguar-plus — última checagem"
pa >/dev/null 2>&1; igual "rodada seguinte: em dia, sem notificar de novo" "$(wc -l < "$SC/notificacoes" | tr -d ' ')" 1
pd_reset 0.46.2; mkt jaguar-plus 0.46.3
pa STUB_QUADRO_FIXO=1 >/dev/null 2>&1
grep -q "quadro mudou" "$PE/.plugin-atualizado" && nok "quadro igual não vira evento" || ok "quadro igual não vira evento"
grep -q "quadro igual antes e depois do update" "$PE/.plugin-diario/log" && ok "quadro igual fica no log" || nok "log do quadro igual"

# 3. update pedindo confirmação
pd_reset 0.46.2; mkt jaguar-plus 0.46.3
pa STUB_UPDATE=confirmar >/dev/null 2>&1; igual "confirmação: sai 2" "$?" 2
igual "user não muda" "$(vu)" 0.46.2
grep -q "scope project" "$SC/calls" && nok "projetos não tentados" || ok "projetos não tentados"
nunca_y
grep -q "pede confirmação" "$SC/notificacoes" && ok "notifica que pede confirmação" || nok "notificação confirmação"
grep -q "NÃO aplicado: pede confirmação" "$PE/.plugin-atualizado" && ok "evento de não aplicado" || nok "evento confirmação"
pd_reset 0.46.2; mkt jaguar-plus 0.46.3
pa STUB_UPDATE_PROJETO=confirmar >/dev/null 2>&1; igual "projeto pede confirmação: sai 2" "$?" 2
grep -q "projetos NÃO atualizados: jaguar-beta(confirmar) jaguar-plus(confirmar)" "$PE/.plugin-atualizado" \
  && ok "lista os projetos pendentes" || nok "pendentes: $(cat "$PE/.plugin-atualizado")"

# 4. mudança de prefixo (jaguar-plus 0.46.2 -> jp 0.47.1)
pd_reset 0.46.2; mkt jp 0.47.1
pa >/dev/null 2>&1
grep -q "PREFIXO MUDOU: /jaguar-plus: -> /jp:: reviva líderes e devs vivos (orq reviver)" "$PE/.plugin-atualizado" \
  && ok "destaca mudança de prefixo" || nok "prefixo: $(head -n1 "$PE/.plugin-atualizado")"
grep -q "prefixo dos comandos mudou" "$SC/notificacoes" && ok "notificação destaca o prefixo" || nok "notificação prefixo"
igual "recorte com 3 versões" "$(grep -c '^        - \*\*' "$PE/.plugin-atualizado")" 3
pd_reset 0.46.2; mkt jaguar-plus 0.47.0
pa >/dev/null 2>&1
grep -q "COMANDOS MUDARAM (ADR 0019, 0.47.0)" "$PE/.plugin-atualizado" && ok "cruzar 0.47.0 sem trocar o nome também destaca" || nok "cruzou 0.47.0"

# 5. marketplace falhando: avisa na 2ª seguida
pd_reset 0.46.2
pa STUB_MKT_FALHA=1 >/dev/null 2>&1; igual "falha: sai 2" "$?" 2
[ ! -e "$SC/notificacoes" ] && ok "1ª falha não notifica" || nok "notificou na 1ª"
pa STUB_MKT_FALHA=1 >/dev/null 2>&1
grep -q "falhou 2x seguidas" "$SC/notificacoes" && ok "2ª falha notifica" || nok "2ª falha"
grep -q "checagem falhou 2x" "$PE/.plugin-atualizado" && ok "2ª falha vira evento" || nok "evento 2ª falha"
pa STUB_MKT_FALHA=1 >/dev/null 2>&1; igual "3ª não repete" "$(wc -l < "$SC/notificacoes" | tr -d ' ')" 1
pa >/dev/null 2>&1; igual "sucesso zera as falhas" "$(cat "$PE/.plugin-diario/falhas")" 0
mkdir "$PE/.plugin-diario/lock"; : > "$SC/calls"
pa >/dev/null 2>&1; igual "lock: rodada concorrente sai sem chamar o claude" "$(wc -l < "$SC/calls" | tr -d ' ')" 0
rmdir "$PE/.plugin-diario/lock"

# 6. agendamento
PL="$PD/LaunchAgents/com.orquestra.plugin-diario.plist"
deve_falhar "horário inválido" "horário inválido" porq plugin-diario instalar 8h
deve_passar "instala" porq plugin-diario instalar
plutil -lint -s "$PL" && ok "plist válido" || nok "plist inválido"
igual "RunAtLoad falso" "$(plutil -extract RunAtLoad raw "$PL")" false
igual "seg a sex" "$(plutil -extract StartCalendarInterval raw "$PL")" 5
igual "08:00" "$(plutil -extract StartCalendarInterval.0.Hour raw "$PL"):$(plutil -extract StartCalendarInterval.4.Minute raw "$PL")" "8:0"
igual "sexta é Weekday 5" "$(plutil -extract StartCalendarInterval.4.Weekday raw "$PL")" 5
igual "programa absoluto" "$(plutil -extract ProgramArguments.0 raw "$PL")" "$HOME_ORQ/scripts/orq-plugin-atualizar"
igual "log fora do /tmp" "$(plutil -extract StandardOutPath raw "$PL")" "$PE/.plugin-diario/launchd.log"
igual "claude absoluto no ambiente" "$(plutil -extract EnvironmentVariables.ORQ_CLAUDE raw "$PL")" "$AQUI/claude-stub"
grep -q "^bootstrap gui/$(id -u) $PL" "$SC/launchctl" && ok "carrega no launchd" || nok "bootstrap"
out="$(porq plugin-diario status 2>&1)"; tem "status mostra o agendamento" "agendado: seg a sex às 08:00"
deve_passar "reinstala em outro horário" porq plugin-diario instalar 07:30
igual "07:30" "$(plutil -extract StartCalendarInterval.2.Hour raw "$PL"):$(plutil -extract StartCalendarInterval.2.Minute raw "$PL")" "7:30"
deve_passar "remove" porq plugin-diario remover
[ ! -e "$PL" ] && ok "plist apagado" || nok "plist ficou"
grep -q "^bootout gui/$(id -u)/com.orquestra.plugin-diario" "$SC/launchctl" && ok "descarrega do launchd" || nok "bootout"

echo "identidade git nos repos"
# raiz própria e config global falsa: a identidade de quem roda os testes não entra
IR="$T/ident"; IE="$IR/.orquestra/demandas"; IG="$T/ident-global"
mkdir -p "$IR/.orquestra" "$IR/worktrees"
git config --file "$IG" user.name "Pessoa Certa"; git config --file "$IG" user.email certa@exemplo
iorq() { env ORQ_RAIZ="$IR" GIT_CONFIG_GLOBAL="$IG" GIT_CONFIG_NOSYSTEM=1 "$@"; }
for r in app api; do
  git init -q "$IR/$r"; git -C "$IR/$r" -c user.email=t@t -c user.name=t commit -q --allow-empty -m init
done
git -C "$IR/app" worktree add -q "$IR/worktrees/app-wt-x" -b feat/x
git -C "$IR/app" branch feat/dois
iorq "$ORQ" nova ident "$T/brief.md" >/dev/null 2>&1; echo implementando > "$IE/ident/estado"
AV="⚠ identidade git"
cala() { if echo "$out" | grep -q "identidade"; then nok "$1 — $out"; else ok "$1"; fi; }

out="$(iorq "$ORQ" status 2>&1)"; cala "sem user.* local: status calado"
out="$(iorq "$ORQ" esperar --max 1 2>&1)"; cala "sem user.* local: esperar calado"
git -C "$IR/app" config user.name "Pessoa Certa"
out="$(iorq "$ORQ" status 2>&1)"; cala "local igual ao global: calado"
git -C "$IR/app" config --unset user.name

# o caso real: git config dentro da worktree ligada vai para o config do repo inteiro
git -C "$IR/worktrees/app-wt-x" config user.name ensaio
git -C "$IR/worktrees/app-wt-x" config user.email ensaio@local
antes="$(cksum < "$IR/app/.git/config")"
out="$(iorq "$ORQ" status 2>&1)"
echo "$out" | grep -q "$AV.*app: user.name = ensaio (esperado: Pessoa Certa)" && ok "status avisa o user.name" || nok "status user.name: $out"
echo "$out" | grep -q "app: user.email = ensaio@local (esperado: certa@exemplo)" && ok "status avisa o user.email" || nok "status user.email: $out"
igual "uma linha por chave, sem repetir na worktree" "$(echo "$out" | grep -c "$AV")" 2
echo "$out" | grep -q "api:" && nok "repo limpo não aparece" || ok "repo limpo não aparece"
out="$(iorq "$ORQ" status ident 2>&1)"; echo "$out" | grep -q "$AV" && ok "status <slug> também avisa" || nok "status slug: $out"
out="$(iorq ORQ_IDENTIDADE=0 "$ORQ" status 2>&1)"; cala "ORQ_IDENTIDADE=0 desliga"
out="$(iorq "$ORQ" dev ident app feat/dois 2>&1)"
echo "$out" | grep -q "$AV" && ok "dev avisa" || nok "dev avisa: $out"
echo "$out" | grep -q "no ar" && ok "dev sobe mesmo assim" || nok "dev sobe: $out"
out="$(iorq "$ORQ" esperar ident --max 1 2>&1)"; cala "esperar <slug> não avisa"
out="$(iorq "$ORQ" esperar --max 1 2>&1)"
echo "$out" | grep -q "^identidade  app: user.name = ensaio" && ok "esperar global acorda" || nok "esperar acorda: $out"
out="$(iorq "$ORQ" esperar --max 1 2>&1)"; cala "esperar avisa uma vez só"
igual "o orq não mexe no config" "$(cksum < "$IR/app/.git/config")" "$antes"

# o comando sugerido remove; se voltar, avisa de novo
iorq "$ORQ" status 2>/dev/null | sed -n 's/^.*remover: //p' > "$T/remover"
igual "um comando de remoção por linha" "$(grep -c '^git config --file ' "$T/remover")" 2
bash "$T/remover"
out="$(iorq "$ORQ" status 2>&1)"; cala "o comando sugerido resolve"
iorq "$ORQ" esperar --max 1 >/dev/null 2>&1
git -C "$IR/app" config user.name ensaio
out="$(iorq "$ORQ" esperar --max 1 2>&1)"
echo "$out" | grep -q "^identidade  app: user.name" && ok "voltou: avisa de novo" || nok "voltou: $out"
git -C "$IR/app" config --unset user.name

# author.* vence user.*: também conta
git -C "$IR/api" config author.email ensaio@local
out="$(iorq "$ORQ" status 2>&1)"
echo "$out" | grep -q "api: author.email = ensaio@local (esperado: certa@exemplo)" && ok "author.* local também avisa" || nok "author.*: $out"
git -C "$IR/api" config --unset author.email

# só na worktree (extensions.worktreeConfig)
git -C "$IR/app" config extensions.worktreeConfig true
git -C "$IR/worktrees/app-wt-x" config --worktree user.name so-aqui
out="$(iorq "$ORQ" status 2>&1)"
echo "$out" | grep -q "worktrees/app-wt-x: user.name = so-aqui" && ok "config --worktree também avisa" || nok "config --worktree: $out"
iorq "$ORQ" status 2>/dev/null | sed -n 's/^.*remover: //p' | bash
out="$(iorq "$ORQ" status 2>&1)"; cala "o comando sugerido resolve na worktree"

# sem identidade global não há com o que comparar
git -C "$IR/app" config user.name unica; : > "$IG"
out="$(iorq "$ORQ" status 2>&1)"; cala "sem identidade global: calado"
for p in lider dev espelho; do
  tr '\n' ' ' < "$HOME_ORQ/prompts/$p.md" | grep -q 'git config`.*git -c user.name=' && ok "$p: regra do git config" || nok "regra do git config em $p"
done
for p in lider dev; do
  tr '\n' ' ' < "$HOME_ORQ/prompts/$p.md" | grep -qE '[Pp]are +\*\*antes de commitar\*\*' && ok "$p: para antes de commitar" || nok "parar antes de commitar em $p"
done

if [ "$falhas" -eq 0 ]; then echo "tudo verde"; else echo "$falhas falha(s)"; exit 1; fi
