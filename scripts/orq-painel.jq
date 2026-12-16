# Render do `orq painel`: recebe os dados locais das demandas e a análise do `orq prs` (por slug,
# com a hora da leitura) e devolve as páginas como "caminho\0html\0". Reaproveita as células e
# datas do orq-prs.jq. Tudo que vem de arquivo ou do GitHub passa por `e` (escape HTML).
include "orq-prs";
include "orq-quadro";

def e: tostring | @html;
def codigo: e | gsub("`(?<c>[^`]+)`"; "<code>\(.c)</code>");
def hist_quando: if . == null or length < 16 then "?" else .[8:10] + "/" + .[5:7] + " " + .[11:16] end;

# --- resumo.md / brief.md ----------------------------------------------------

def secao_md($re):
  split("\n")
  | reduce .[] as $l ({em: false, out: []};
      if ($l | test("^#{1,6}\\s")) then .em = ($l | test($re; "i"))
      elif .em then .out += [$l | sub("^\\s+"; "") | sub("\\s+$"; "")] else . end)
  | .out | map(select(length > 0)) | join(" ") | if length == 0 then null else . end;

def linhas($re):
  split("\n")
  | reduce .[] as $l ({em: false, out: []};
      if ($l | test("^#{1,6}\\s")) then .em = ($l | test($re; "i"))
      elif .em then .out += [$l | sub("^\\s+"; "") | sub("\\s+$"; "")] else . end)
  | .out | map(select(length > 0));

def titulo_brief: sub("^#+\\s*"; "") | sub("^Brief\\s*[—–-]\\s*"; "") | if length == 0 then null else . end;

# --- arquivos ----------------------------------------------------------------

def dirn: split("/") | .[:-1] | join("/");
def base: split("/") | last;
def ext: (capture("(?<x>\\.[^./]+)$").x) // "";
def prefixo:
  . as $xs | $xs[0] as $a
  | first(range(0; ($a | length) + 1) as $i
          | select($i == ($a | length) or any($xs[]; .[$i:$i + 1] != $a[$i:$i + 1])) | $a[0:$i]);

# caminhos -> [{rotulo, n, lista}]: pasta com até 2 arquivos lista os caminhos; com mais, vira
# "pasta/<prefixo comum>*.<ext> (N)" (ou "pasta/ (N)" com extensões diferentes)
def grupos:
  unique | group_by(dirn)
  | map((.[0] | dirn) as $d
        | if length <= 2 then .[] | {rotulo: ., n: 1, lista: [.]}
          else (map(base)) as $bs | ($bs | map(ext) | unique) as $xs | ($bs | prefixo) as $p
            | {n: length, lista: .,
               rotulo: (if ($xs | length) == 1
                        then ($d | if . == "" then "" else . + "/" end)
                             + (if ($p | length) >= 3 then $p else "" end) + "*" + $xs[0]
                        elif $d == "" then "(raiz)" else $d + "/" end)}
          end);

# --- modelo de uma demanda ------------------------------------------------------

def fase_nome: {"nova": "nova", "investigando": "investigando", "spec-pronto": "spec pronto",
  "aprovado": "aprovado", "implementando": "implementando", "pr-aberto": "PR aberto",
  "concluida": "concluída"}[.] // .;

def quem_passo:
  if test("rodada de review a tratar|abrir o PRD|regravar") then "líder"
  elif test("repo sem topologia") then "?"
  elif test("aguarda review") then "revisor"
  else "você" end;

def links_locais:
  split("\n") | map(capture("https://github\\.com/(?<owner>[^/ ]+)/(?<repo>[^/ ]+)/pull/(?<n>[0-9]+)")
    | {owner, repo, number: (.n | tonumber), url: "https://github.com/\(.owner)/\(.repo)/pull/\(.n)"})
  | unique_by([.repo, .number]);

def modelo($c):
  . as $l
  | ($l.prs | links_locais | map([.repo, .number]) | sort) as $locais
  # concluída: só dados locais; links regravados depois da leitura: a leitura não vale mais
  | (if $l.fase == "concluida" then null
     elif $c[$l.slug] != null and ($locais | length) > 0
          and ([$c[$l.slug].analise.prs[] | [.repo, .number]] | unique | sort) != ($locais | unique)
     then null else $c[$l.slug] end) as $p
  # nota de várias linhas (os links do pr-aberto) continua na entrada anterior
  | ($l.historico | split("\n")
     | reduce .[] as $x ([]; if ($x | test("^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}( |$)"))
                            then . + [{ts: $x[0:19], txt: $x[20:]}]
                            elif length > 0 and ($x | length) > 0 then .[-1].txt += " · " + $x else . end)) as $hist
  | ($p.analise // null) as $a
  | ([$a.repos[]? | select(.passo != null) | {repo, passo, quem: (.passo | quem_passo)}]) as $passos
  | ([$a.repos[]? | select(.falhou)] | length > 0) as $repoFalhou
  | (if $a then $a.prs else ($l.prs | links_locais) end) as $prs
  | { slug: $l.slug, fase: $l.fase, docs: $l.docs, historico: $hist,
      mudou: ($hist | last | .ts // null),
      oque: (($l.resumo | secao_md("^#+\\s*o que [eé]\\s*$")) // ($l.brief | titulo_brief) // "(sem descrição)"),
      feitoLinhas: ($l.resumo | linhas("^#+\\s*o que foi feito")),
      feito: ($l.resumo | secao_md("^#+\\s*o que foi feito")),
      temResumo: ($l.resumo | length > 0),
      dadosEm: $p.dadosEm, falhou: ($p.falhou // false), analise: ($a != null), prs: $prs,
      alertas: [$a.repos[]?.alertas[]? | {pr: (.pr | rotulo), tipo, msg}],
      arquivos: [ $prs | group_by(.repo)[] | {repo: .[0].repo, caminhos: ([.[].arquivos[]?] | unique),
                  truncado: any(.[]; (.arquivosTotal // 0) > (.arquivos // [] | length))}
                  | select(.caminhos | length > 0) ],
      passos: $passos }
  | . + ( if .fase == "spec-pronto" then {quem: "você", proximo: "aprovar ou ajustar o spec"}
          elif .fase == "concluida" then {quem: null, proximo: "concluída"}
          elif .fase == "pr-aberto" then
            if $a == null then {quem: "?", proximo: "PRs ainda não lidos: rode `orq painel`"}
            elif ($passos | length) == 0 then
              (if $repoFalhou then {quem: "?", proximo: "indeterminado (GitHub não respondeu)"}
               else {quem: "você", proximo: "tudo merjado e aplicado — pode fechar: `orq fechar \(.slug)`"} end)
            else {quem: (if any($passos[]; .quem == "você") then "você"
                         elif any($passos[]; .quem == "revisor") then "revisor" else "líder" end),
                  proximo: ($passos | map("\(.repo): \(.passo)") | join("; "))} end
          else {quem: "líder", proximo: ({"nova": "líder subindo", "investigando": "líder investigando e escrevendo o spec",
                 "aprovado": "líder vai começar a implementação", "implementando": "implementação em andamento"}[.fase]
                 // "fase \(.fase)")} end );

# --- HTML ---------------------------------------------------------------------

def css: "
:root{--bg:#f6f7f9;--card:#fff;--tx:#1d2330;--mut:#5f6b7a;--bd:#dde2e8;--lk:#1f5fbf;--code:#eef1f5;
--voce:#b4530a;--voce-bg:#fff1e3;--rev:#5b3fbf;--rev-bg:#efeafd;--lid:#2c6e49;--lid-bg:#e5f4ea;--warn:#a3271b;--warn-bg:#fdecea;
--f-inv:#8a94a6;--f-spec:#d98a00;--f-impl:#2f6fde;--f-pr:#7a4fd6;--f-ok:#9aa3ae}
@media (prefers-color-scheme:dark){:root{--bg:#12151b;--card:#1b2029;--tx:#e6e9ef;--mut:#9aa5b4;--bd:#2c3340;--lk:#7fb0ff;--code:#262d39;
--voce:#ffb26b;--voce-bg:#3a2714;--rev:#b9a5ff;--rev-bg:#2a2343;--lid:#8fd4a8;--lid-bg:#183323;--warn:#ff9b8f;--warn-bg:#3b1a17;
--f-inv:#6c7689;--f-spec:#e0a020;--f-impl:#5b8ff0;--f-pr:#9d7cf0;--f-ok:#59616d}}
*{box-sizing:border-box}[hidden]{display:none!important}
body{margin:0;background:var(--bg);color:var(--tx);font:15px/1.45 -apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,sans-serif}
.wrap{max-width:920px;margin:0 auto;padding:20px 16px 40px}
h1{font-size:22px;margin:0 0 4px}h2{font-size:15px;margin:22px 0 8px;color:var(--mut);text-transform:uppercase;letter-spacing:.04em}
h3{font-size:14px;margin:14px 0 6px}a{color:var(--lk)}code{background:var(--code);padding:1px 5px;border-radius:4px;font-size:.92em;overflow-wrap:anywhere}
.meta{color:var(--mut);font-size:13px;margin:0}
input[type=search]{width:100%;margin:14px 0 6px;padding:10px 12px;border:1px solid var(--bd);border-radius:8px;background:var(--card);color:var(--tx);font-size:15px}
.aviso{background:var(--warn-bg);color:var(--warn);border-radius:8px;padding:10px 12px;margin:12px 0;font-size:14px}
.card{display:block;text-decoration:none;color:inherit;background:var(--card);border:1px solid var(--bd);border-left:5px solid var(--f-inv);
border-radius:10px;padding:12px 14px;margin:10px 0}
a.card:hover{border-color:var(--lk)}
.f-spec-pronto{border-left-color:var(--f-spec)}.f-aprovado,.f-implementando{border-left-color:var(--f-impl)}
.f-pr-aberto{border-left-color:var(--f-pr)}.f-concluida{border-left-color:var(--f-ok)}
.topo{display:flex;flex-wrap:wrap;gap:6px 10px;align-items:baseline}
.slug{font-weight:650;font-size:16px}.fase{font-size:12px;text-transform:uppercase;letter-spacing:.04em;color:var(--mut)}
.quando{margin-left:auto;font-size:12px;color:var(--mut)}
.card p{margin:6px 0 0}.mini{font-size:13px;color:var(--mut)}
.quem{display:inline-block;font-size:12px;font-weight:600;border-radius:999px;padding:1px 8px;margin-right:6px}
.q-você{color:var(--voce);background:var(--voce-bg)}.q-revisor{color:var(--rev);background:var(--rev-bg)}
.q-líder{color:var(--lid);background:var(--lid-bg)}.q-x{color:var(--mut);background:var(--code)}
.warn{color:var(--warn)}
details{margin:6px 0}summary{cursor:pointer}
.concl summary{font-weight:600;padding:8px 0}
.tab{overflow-x:auto}table{border-collapse:collapse;width:100%;font-size:14px}
th,td{overflow-wrap:break-word;text-align:left;padding:6px 8px;border-bottom:1px solid var(--bd);vertical-align:top}th{color:var(--mut);font-weight:600}
ul{padding-left:20px;margin:4px 0}li{margin:2px 0;overflow-wrap:anywhere}
.lista{color:var(--mut);font-size:13px}
ol.hist{padding-left:0;list-style:none;font-size:13px}ol.hist li{padding:3px 0;border-bottom:1px dashed var(--bd)}
ol.hist .ts{color:var(--mut);margin-right:8px;white-space:nowrap}
@media (max-width:560px){table,tbody,tr,td{display:block}tr:first-child{display:none}tr{border-bottom:1px solid var(--bd);padding:6px 0}td{border:0;padding:1px 0}}
footer{margin-top:28px;color:var(--mut);font-size:12px}
";

def pagina($titulo; $corpo; $js):
  "<!doctype html>\n<html lang=\"pt-BR\"><head><meta charset=\"utf-8\">"
  + "<meta name=\"viewport\" content=\"width=device-width,initial-scale=1\">"
  + "<title>\($titulo | e)</title><style>\(css)</style></head>\n<body><div class=\"wrap\">\n"
  + $corpo + "\n<footer>Situação e próximo passo vêm da fila do <code>/\(jp):flow</code> (o mesmo cálculo do "
  + "<code>orq prs --quadro</code>); o passo canônico de uma demanda é o <code>/\(jp):flow</code> na branch dela.</footer></div>"
  + (if $js == "" then "" else "<script>\($js)</script>" end) + "</body></html>\n";

def chip_quem: if . == null then "" else "<span class=\"quem q-\(if . == "?" then "x" else . end)\">\(e)</span>" end;
def cls_fase: "f-" + (gsub("[^a-z-]"; ""));

def busca:
  [.slug, .oque, (.feito // ""), .fase, .proximo, (.prs[] | "\(.repo) #\(.number)"), (.arquivos[].caminhos[])] | join(" ");

def resumo_arquivos:
  [.arquivos[] | "\(.repo) \(.caminhos | length)\(if .truncado then "+" else "" end) arq."] | join(" · ");

def card:
  . as $m
  | "<a class=\"card \($m.fase | cls_fase)\" href=\"\($m.slug | @uri)/resumo.html\" data-busca=\"\($m | busca | e)\">"
  + "<div class=\"topo\"><span class=\"slug\">\($m.slug | e)</span><span class=\"fase\">\($m.fase | fase_nome | e)</span>"
  + "<span class=\"quando\">mudou \($m.mudou | hist_quando)</span></div>"
  + "<p>\($m.oque | codigo)</p>"
  + (if $m.fase == "concluida" then "" else "<p>\($m.quem | chip_quem)\($m.proximo | codigo)</p>" end)
  + ( [ (if ($m.prs | length) > 0 then "\($m.prs | length) PR(s)" else empty end),
        (([$m.alertas[] | select(.tipo != "info")] | length) as $n | if $n > 0 then "<span class=\"warn\">⚠ \($n) alerta(s)</span>" else empty end),
        (if ($m.arquivos | length) > 0 then ($m | resumo_arquivos | e) else empty end),
        (if $m.temResumo then empty else "sem resumo.md" end) ]
      | if length == 0 then "" else "<p class=\"mini\">" + join(" · ") + "</p>" end )
  + "</a>";

def linha_pr:
  "<tr><td><b>\(.repo | e)</b> <a href=\"\(.url // "https://github.com/\(.owner)/\(.repo)/pull/\(.number)" | e)\" target=\"_blank\" rel=\"noopener\">#\(.number)</a>"
  + (if .papel then " <span class=\"fase\">\(.papel | e)</span>" else "" end)
  + (if .title then "<br><span class=\"lista\">\(.title | e)</span>" else "" end) + "</td>"
  + (if .state or .erro or .falhou then "<td>\(celula_estado | e)</td><td>\(celula_merge | e)</td>"
     else "<td colspan=\"2\" class=\"lista\">não lido do GitHub</td>" end) + "</tr>";

def item_grupo:
  if .n == 1 then "<li><code>\(.rotulo | e)</code></li>"
  else "<li><details><summary><code>\(.rotulo | e)</code> (\(.n))</summary><ul class=\"lista\">"
       + (.lista | map("<li>\(e)</li>") | join("")) + "</ul></details></li>" end;

# listas "- x" do resumo.md viram <ul>; o resto, parágrafo
def texto_feito:
  if .feito == null then "<p><span class=\"lista\">sem <code>resumo.md</code> ainda</span></p>"
  elif any(.feitoLinhas[]; test("^[-*] "))
  then ([.feitoLinhas[] | select(test("^[-*] ") | not)] | if length > 0 then "<p>\(join(" ") | codigo)</p>" else "" end)
       + "<ul>" + ([.feitoLinhas[] | select(test("^[-*] ")) | "<li>\(sub("^[-*] "; "") | codigo)</li>"] | join("")) + "</ul>"
  else "<p>\(.feito | codigo)</p>" end;

# markdown curto do quadro (links e `código`) -> HTML, escapado antes
def md_html: e | gsub("\\[(?<t>[^\\]]+)\\]\\((?<u>https://[^)\\s\"]+)\\)"; "<a href=\"\(.u)\">\(.t)</a>")
  | gsub("`(?<c>[^`]+)`"; "<code>\(.c)</code>") | gsub("\\*\\*(?<b>[^*]+)\\*\\*"; "<b>\(.b)</b>");

# $q: a linha da demanda no quadro (o mesmo próximo passo do índice) ou null
def detalhe($agora; $q):
  . as $m
  | pagina("\($m.slug) — demanda";
      "<p class=\"meta\"><a href=\"../painel.html\">← todas as demandas</a></p>"
      + "<h1>\($m.slug | e)</h1><p class=\"meta\">\($m.fase | fase_nome | e) · mudou \($m.mudou | hist_quando) · página gerada \($agora | quando)</p>"
      + (if $m.falhou then "<div class=\"aviso\">⚠ O GitHub não respondeu na última leitura; PRs de \($m.dadosEm | quando).</div>" else "" end)
      + "<h2>O que é</h2><p>\($m.oque | codigo)</p>"
      + "<h2>O que foi feito</h2>" + texto_feito
      + (if $m.fase == "concluida" then ""
         elif $q != null then
           "<h2>Próximo</h2>"
           + (if $q.segurada then "<p>⏸ segurada\(if ($q.segurada.motivo // "") != "" then ": \($q.segurada.motivo | e)" else "" end)</p>" else "" end)
           + "<p class=\"meta\">\($q.situacao | e)</p><ul>"
           + ([$q.itens[] | select(.texto != null)] | map("<li>\(if .nivel == "alerta" then "⚠ " else "" end)\(if .pessoa then "<b>\(.pessoa | e):</b> " else "" end)\(.texto | md_html)</li>") | join(""))
           + "</ul>"
         else
          "<h2>Próximo</h2><p>\($m.quem | chip_quem)"
          + (if ($m.passos | length) > 1 then "</p><ul>" + ($m.passos | map("<li>\(.quem | chip_quem)<b>\(.repo | e)</b>: \(.passo | codigo)</li>") | join("")) + "</ul>"
             else "\($m.proximo | codigo)</p>" end) end)
      + "<h2>PRs</h2>"
      + (if ($m.prs | length) == 0 then "<p class=\"lista\">Nenhum PR registrado.</p>"
         else "<p class=\"meta\">\(if $m.analise then "lidos do GitHub em \($m.dadosEm | quando)" else "só os links do arquivo <code>prs</code> (sem leitura do GitHub)" end)</p>"
              + "<div class=\"tab\"><table><tr><th>PR</th><th>Estado</th><th>Merge</th></tr>"
              + ($m.prs | map(linha_pr) | join("")) + "</table></div>" end)
      + (if ($m.alertas | length) > 0
         then "<ul>" + ($m.alertas | map("<li class=\"\(if .tipo == "info" then "lista" else "warn" end)\">\(if .tipo == "info" then "ℹ" else "⚠" end) \(.pr | e): \(.msg | codigo)</li>") | join("")) + "</ul>"
         else "" end)
      + "<h2>Arquivos mexidos</h2>"
      + (if ($m.arquivos | length) == 0
         then "<p class=\"lista\">\(if $m.analise then "Nenhum arquivo nos PRs." else "Ainda sem leitura dos PRs." end)</p>"
         else ($m.arquivos | map("<h3>\(.repo | e) <span class=\"lista\">(\(.caminhos | length)\(if .truncado then ", mais de 100 no PR: lista parcial" else "" end))</span></h3><ul>"
                 + (.caminhos | grupos | map(item_grupo) | join("")) + "</ul>") | join("")) end)
      + (if ($m.docs | length) > 0
         then "<h2>Documentos da demanda</h2><p>" + ($m.docs | map("<a href=\"\(@uri)\">\(e)</a>") | join(" · ")) + "</p>" else "" end)
      + (if ($m.historico | length) > 0
         then "<h2>Histórico</h2><ol class=\"hist\">"
              + ($m.historico | reverse | map("<li><span class=\"ts\">\(.ts | hist_quando)</span>\(.txt | e)</li>") | join("")) + "</ol>"
         else "" end);
      "");

# --- índice: o quadro agrupado por quem tem a vez (spec painel-quadro) -----------
# Tudo vem do `modelo` do orq-quadro.jq (o mesmo cálculo do `orq prs --quadro`); aqui só se desenha.

def css_quadro: "
:root{--ok:#1f7a3a;--ok-bg:#e4f4e8;--info:#1d5fa8;--info-bg:#e2edfa;--vio:#6a3fb5;--vio-bg:#efe7fb;--cin:#ececea;--amb:#9a5b00;--amb-bg:#fdf0d8}
@media (prefers-color-scheme:dark){:root{--ok:#6fd08c;--ok-bg:#17321f;--info:#8ab8f0;--info-bg:#142a44;--vio:#c3a6f5;--vio-bg:#2a1f3d;--cin:#2a2a28;--amb:#f0b65a;--amb-bg:#3a2a10}}
.wrap{max-width:1280px}.andou{margin:6px 0 0;font-size:13px}
.cab{display:flex;flex-wrap:wrap;align-items:center;gap:8px 16px}.atu{display:inline-flex;gap:10px;align-items:center;margin-left:auto;font-size:14px}
#atualizar{font:inherit;font-size:13px;padding:5px 12px;border-radius:8px;border:1px solid var(--bd);background:var(--card);color:var(--tx);cursor:pointer}
#atualizar:hover{border-color:var(--lk)}#atualizar:disabled{opacity:.6;cursor:progress}
.cnts{display:flex;flex-wrap:wrap;gap:8px;align-items:center;position:sticky;top:0;z-index:2;background:var(--bg);padding:10px 0;margin:10px 0 14px;border-bottom:1px solid var(--bd)}
.cnt{display:inline-flex;gap:6px;align-items:center;text-decoration:none;color:inherit;padding:4px 10px;border-radius:999px;background:var(--card);border:1px solid var(--bd);font-size:13px}
.cnt b{font-size:14px}.cnt.k-voce{background:var(--amb-bg);border-color:var(--amb);color:var(--amb)}
.cnts input[type=search]{width:auto;min-width:220px;margin:0 0 0 auto;padding:5px 10px;font-size:13px}
section.vez{margin:0 0 22px}section.vez h2{display:flex;gap:8px;align-items:center;text-transform:none;letter-spacing:0;font-size:15px;color:var(--tx);margin:0 0 8px}
section.vez h2 small{color:var(--mut);font-weight:400}section.k-voce h2{color:var(--amb)}
.row{display:grid;grid-template-columns:minmax(200px,1.1fr) minmax(280px,2fr) minmax(260px,1.6fr);gap:6px 18px;align-items:start;
background:var(--card);border:1px solid var(--bd);border-left:4px solid var(--bd);border-radius:8px;padding:10px 14px;margin-bottom:6px}
.k-voce .row{border-left-color:var(--amb)}.k-pessoa .row{border-left-color:var(--info)}.k-cs .row{border-left-color:var(--vio)}
.k-lider .row{border-left-color:var(--mut)}.k-seg .row{border-left-color:var(--cin);opacity:.85}.k-fechar .row{border-left-color:var(--ok)}
.row.alerta{border-left-color:var(--warn)!important;background:linear-gradient(90deg,var(--warn-bg),var(--card) 40%)}
.row .slug{text-decoration:none;color:inherit;font-size:15px}.row .slug:hover{text-decoration:underline}.kb{font-size:12px;margin-left:6px;text-decoration:none}
.sub{margin-top:4px;display:flex;flex-wrap:wrap;gap:4px}
.est,.selo{font-size:12px;padding:1px 7px;border-radius:5px;white-space:nowrap}
.e-antes{background:var(--cin)}.e-rev{background:var(--info-bg);color:var(--info)}.e-stg{background:var(--vio-bg);color:var(--vio)}
.e-prd{background:var(--amb-bg);color:var(--amb)}.e-ok{background:var(--ok-bg);color:var(--ok)}.e-alerta{background:var(--warn-bg);color:var(--warn)}
.s-ok{background:var(--ok-bg);color:var(--ok)}.s-warn{background:var(--amb-bg);color:var(--amb)}.s-pend,.s-mute{background:var(--cin);color:var(--mut)}
.passo{font-size:14px}.dono{font-weight:600;font-size:12px;padding:1px 7px;border-radius:5px;background:var(--cin);margin-right:4px}
.k-voce .dono{background:var(--amb-bg);color:var(--amb)}.dono.outro{font-weight:400;margin:0 0 0 4px}.alt{color:var(--warn);margin-right:4px}
.mais{font-size:12px;color:var(--mut);border:1px solid var(--bd);border-radius:5px;padding:0 5px;cursor:help;margin-left:4px}
.linha2{color:var(--mut);font-size:12.5px;margin-top:3px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.prs{display:flex;flex-direction:column;gap:4px}.repo{display:flex;gap:5px;align-items:center}
.rn{font-size:12px;color:var(--mut);min-width:64px}
.pr{font-size:12px;text-decoration:none;color:inherit;padding:1px 7px;border-radius:5px;border:1px solid var(--bd);white-space:nowrap}
.pr i{font-style:normal;opacity:.85}.pr.p-merjado{background:var(--ok-bg);color:var(--ok);border-color:transparent}
.pr.p-aprovado{background:var(--info-bg);color:var(--info);border-color:transparent}
.pr.p-conflito{background:var(--warn-bg);color:var(--warn);border-color:var(--warn)}.pr.p-fechado,.pr.p-rascunho{opacity:.6}
.vazio{color:var(--mut);font-size:12px}
.leg{color:var(--mut);font-size:12px;margin-top:24px;border-top:1px solid var(--bd);padding-top:10px;line-height:2}.leg .pr,.leg .est{margin-right:4px}
@media (max-width:900px){.row{grid-template-columns:1fr}.cnts input[type=search]{margin:0;width:100%}}
";

# markdown do quadro -> texto simples (sem link nem comando), para a linha de relance
def md_plano: gsub("\\[(?<t>[^\\]]+)\\]\\([^)]+\\)"; .t) | gsub(" ?\\(`[^`]+`\\)"; "") | gsub("\\*\\*"; "");

def SECOES: ["voce", "pessoa", "cs", "lider", "outros", "seg", "fechar"];
def secao_chave: if .secao == "pessoa" then "pessoa:\(.dono)" else .secao end;
def secao_titulo($cfg): if .secao == "voce" then "Com você" elif .secao == "pessoa" then "Com o \(.dono)"
  elif .secao == "cs" then "Com o \($cfg.validacao)" elif .secao == "lider" then "Com os líderes"
  elif .secao == "seg" then "Seguradas" elif .secao == "fechar" then "Podem fechar" else "Sem dono definido" end;
def secao_icone: {"voce": "✋", "pessoa": "👀", "cs": "🧪", "lider": "🛠", "seg": "⏸", "fechar": "🏁", "outros": "❔"}[.secao];
def ancora: "vez-" + (secao_chave | ascii_downcase | gsub("[^a-z0-9]+"; "-"));

def estado_cls: if test("⚠") then "e-alerta" elif test("^✅") then "e-ok" elif test("PRD") then "e-prd"
  elif test("STG") then "e-stg" elif test("[Rr]eview|[Aa]provado|par incompleto") then "e-rev" else "e-antes" end;

# situação do PR (só o que o GitHub já deu ao orq-prs)
def sit_pr: if .state == "MERGED" then "merjado" elif .state == "CLOSED" then "fechado"
  elif .conflito == true then "conflito" elif .draft == true then "rascunho"
  elif ([.reviews[]? | select(.state == "APPROVED")] | length > 0) then "aprovado" else "aberto" end;

# os PRs por repo, na ordem de merge; rodadas anteriores (merjadas/fechadas) do mesmo papel viram "+N"
def pills($cfg):
  ($cfg.ordemMerge // []) as $ordem
  | [ group_by(.repo)[] | sort_by(.number)
      | (.[0].repo) as $r
      | (map(.papel // "?") | unique) as $papeis
      | ([ $papeis[] as $pp | [.[] | select((.papel // "?") == $pp)] | .[:-1][] | select(.state | IN("MERGED", "CLOSED")) ]) as $velhos
      | {repo: $r, ord: (($ordem | index($r)) // 99),
         ativos: [.[] | . as $p | select(any($velhos[]; .number == $p.number) | not)]
                 | sort_by(if .papel == "STG" then 0 else 1 end, .number),
         velhos: $velhos} ]
  | sort_by(.ord)
  | map("<span class=\"repo\"><span class=\"rn\">\(.repo | nome_repo($cfg) | e)</span>"
        + (.ativos | map((sit_pr) as $s
            | "<a class=\"pr p-\($s)\" href=\"\(.url // "https://github.com/\(.owner)/\(.repo)/pull/\(.number)" | e)\" title=\"\(.title // "" | e)\"><b>\(.papel // "?" | e)</b> #\(.number) <i>\($s)</i></a>") | join(""))
        + (if (.velhos | length) > 0 then "<span class=\"mais\" title=\"rodadas anteriores: \(.velhos | map("#\(.number)") | join(", "))\">+\(.velhos | length)</span>" else "" end)
        + "</span>")
  | join("");

def linha_quadro($cfg):
  . as $d
  | [.itens[] | select(.texto != null)] as $its
  | (([$its[] | select(.nivel == "alerta")] + $its) | first // null) as $p1
  | ([$its[] | select(. != $p1) | .texto | md_plano]) as $resto
  | ( [ (if .segurada then "⏸ segurada\(if (.segurada.motivo // "") != "" then ": \(.segurada.motivo)" else "" end)" else empty end),
        (.infos[] | "ℹ \(.)"), (.notaCurta // empty) ] | join(" · ") ) as $l2
  | "<article class=\"row\(if .alerta then " alerta" else "" end)\" data-busca=\"\("\(.slug) \(.situacao) \([$its[].texto | md_plano] | join(" "))" | e)\">"
    + "<div><a class=\"slug\" href=\"\(.slug | @uri)/resumo.html\">\(.slug | e)</a>"
    + (if .card then "<a class=\"kb\" href=\"\(.card | e)\" title=\"card / QA plan\">card ↗</a>" else "" end)
    + "<div class=\"sub\"><span class=\"est \(.situacao | estado_cls)\">\(.situacao | e)</span>"
    + (if .stg then (.stg | sub("^🧪 teste STG"; "🧪 STG")) as $t
         | "<span class=\"selo \(if $t | test("✅") then "s-ok" elif $t | test("⚠") then "s-warn" elif $t | test("pendente") then "s-pend" else "s-mute" end)\">\($t | e)</span>" else "" end)
    + (if .velho then "<span class=\"selo s-warn\" title=\"o GitHub não respondeu: leitura anterior\">leitura anterior</span>" else "" end)
    + "</div></div>"
    + "<div><div class=\"passo\">"
    + ( if .fechado and $p1 == null then "Pode fechar: <code>orq fechar \(.slug | e)</code>"
        elif $p1 == null then "<span class=\"vazio\">sem próximo passo</span>"
        else (if $p1.nivel == "alerta" then "<span class=\"alt\">⚠</span>" else "" end)
             + (if $p1.pessoa then "<span class=\"dono\">\($p1.pessoa | e)</span>" else "" end)
             + ($p1.texto | md_plano | e)
             + (if ($resto | length) > 0 then "<span class=\"mais\" title=\"\($resto | join(" · ") | e)\">+\($resto | length)</span>" else "" end)
             + (.outros | map(select(. != $p1.pessoa)) | map("<span class=\"dono outro\">\(e)</span>") | join(""))
        end )
    + "</div>"
    + (if $l2 != "" then "<div class=\"linha2\" title=\"\(([(.nota.texto // empty)] + [$l2]) | first | e)\">\($l2 | e)</div>" else "" end)
    + "</div>"
    + "<div class=\"prs\">\(if (.prs | length) == 0 then "<span class=\"vazio\">sem PR</span>" else (.prs | pills($cfg)) end)</div>"
    + "</article>";

# recarga a cada RECARGA_S (guardando rolagem e filtro) e o botão "Atualizar agora": servido pelo
# `orq painel --servir`, faz POST /atualizar e recarrega ao fim; aberto como arquivo, mostra o comando
def RECARGA_S: 150;
def js_quadro: "const q=document.getElementById('q'),c=document.getElementById('concl');"
  + "const K='orq-painel',b=document.getElementById('atualizar');let ocupado=false;"
  + "function guardar(){try{sessionStorage.setItem(K,JSON.stringify({y:scrollY,q:q.value}))}catch(e){}}"
  + "function recarregar(){guardar();location.reload()}"
  + "b.addEventListener('click',async()=>{if(location.protocol==='file:'){document.getElementById('sem-servidor').hidden=false;return}"
  + "ocupado=true;b.disabled=true;b.textContent='atualizando…';"
  + "try{const r=await fetch('/atualizar',{method:'POST'});if(!r.ok)throw new Error(r.status)}"
  + "catch(e){b.disabled=false;b.textContent='falhou: rode orq painel';ocupado=false;return}recarregar()});"
  + "setInterval(()=>{if(!ocupado&&!document.hidden)recarregar()},\(RECARGA_S * 1000));"
  + "document.addEventListener('visibilitychange',()=>{if(!document.hidden&&!ocupado&&performance.now()>\(RECARGA_S * 1000))recarregar()});"
  + "q.addEventListener('input',()=>{const t=q.value.trim().toLowerCase();"
  + "document.querySelectorAll('[data-busca]').forEach(x=>{x.hidden=!!t&&!x.dataset.busca.toLowerCase().includes(t)});"
  + "document.querySelectorAll('section.vez').forEach(s=>{s.hidden=!s.querySelector('[data-busca]:not([hidden])')});"
  + "if(c)c.open=!!t||c.dataset.aberto==='1'});"
  + "if(c)c.addEventListener('toggle',()=>{if(!q.value.trim())c.dataset.aberto=c.open?'1':'0'});"
  + "try{const v=JSON.parse(sessionStorage.getItem(K)||'null');sessionStorage.removeItem(K);"
  + "if(v){if(v.q){q.value=v.q;q.dispatchEvent(new Event('input'))}scrollTo(0,v.y||0)}}catch(e){}";

def indice_quadro($cfg; $mq; $feitas; $aviso; $agora; $modo):
  ($mq.demandas | group_by(secao_chave)
   | sort_by((.[0].secao) as $s | [(SECOES | index($s)) // 50, .[0].dono // ""])) as $grupos
  | ($mq.desde) as $desde
  | pagina("Demandas";
      "<style>\(css_quadro)</style>"
      + "<div class=\"cab\"><h1>Demandas</h1>"
      + "<span class=\"atu\"><b id=\"atualizado\">"
      + (if $mq.geradoEm then "atualizado às \($mq.geradoEm | localtime | strftime("%H:%M"))"
           + (if ($mq.geradoEm | localtime | strftime("%d/%m")) != ($agora | localtime | strftime("%d/%m")) then " de \($mq.geradoEm | localtime | strftime("%d/%m"))" else "" end)
         else "ainda sem medição" end) + "</b>"
      + "<button id=\"atualizar\" type=\"button\">Atualizar agora</button></span></div>"
      + "<p id=\"sem-servidor\" class=\"aviso\" hidden>Aberto como arquivo, o botão não alcança o orq. Rode <code>orq painel</code> no terminal"
      + " (a página recarrega sozinha) ou abra pelo servidor: <code>orq painel --servir</code> e <a href=\"http://127.0.0.1:8765/\">http://127.0.0.1:8765/</a>.</p>"
      + "<p class=\"meta\">"
      + (if $mq.geradoEm then "medido \($mq.geradoEm | quando)" else "rode <code>orq painel</code>" end)
      + (if $mq.filaEm then " · fila do flow de \($mq.filaEm | localtime | strftime("%H:%M"))\(if ($mq.filaIdade // 0) >= 15 then " (\($mq.filaIdade) min atrás)" else "" end)" else "" end)
      + " · \($mq.demandas | length) em voo"
      + (if $modo == "local" then " · página regravada \($agora | quando) sem nova leitura" else "" end) + "</p>"
      + "<p class=\"andou\">↻ "
      + ( if $desde == null then "Primeira medição."
          elif ($mq.mudancas | length) == 0 then
            "Nada andou desde \($desde | localtime | strftime("%H:%M"))\(($mq.pessoasPendentes) as $p | if ($p | length) > 0 then " — tudo depende de \($p | if length > 1 then (.[:-1] | join(", ")) + " e " + .[-1] else .[0] end)" else "" end)."
          else "Desde \($desde | quando): " + ($mq.mudancas[:4] | join("; ")) + (if ($mq.mudancas | length) > 4 then " (+\(($mq.mudancas | length) - 4))" else "" end) + "." end | e) + "</p>"
      + (if $aviso != "" then "<div class=\"aviso\">⚠ \($aviso | e)</div>" else "" end)
      + ($mq.avisos | map("<div class=\"aviso\">ℹ \(e)</div>") | join(""))
      + "<nav class=\"cnts\">"
      + ($grupos | map(.[0] as $g | "<a class=\"cnt k-\($g.secao)\" href=\"#\($g | ancora)\"><span>\($g | secao_icone)</span> \($g | secao_titulo($cfg) | e) <b>\(length)</b></a>") | join(""))
      + "<input id=\"q\" type=\"search\" placeholder=\"filtrar: slug, estado, PR, pessoa\" aria-label=\"filtrar demandas\" autocomplete=\"off\"></nav>"
      + (if ($mq.demandas | length) == 0 then "<p class=\"meta\">Nenhuma demanda em voo.</p>" else "" end)
      + ($grupos | map(.[0] as $g
          | "<section class=\"vez k-\($g.secao)\" id=\"\($g | ancora)\"><h2>\($g | secao_icone) \($g | secao_titulo($cfg) | e) <small>\(length)</small></h2>"
            + (map(linha_quadro($cfg)) | join("\n")) + "</section>") | join("\n"))
      + (if ($feitas | length) > 0
         then "\n<details class=\"concl\" id=\"concl\" data-aberto=\"0\"><summary>Concluídas (\($feitas | length))</summary>"
              + ($feitas | map(card) | join("\n")) + "</details>"
         else "" end)
      + "<div class=\"leg\"><b>Legenda</b> · PR: <span class=\"pr p-aberto\"><b>STG</b> #1 <i>aberto</i></span><span class=\"pr p-aprovado\"><b>STG</b> #1 <i>aprovado</i></span>"
      + "<span class=\"pr p-merjado\"><b>STG</b> #1 <i>merjado</i></span><span class=\"pr p-conflito\"><b>PRD</b> #1 <i>conflito</i></span>"
      + " · Estado: <span class=\"est e-antes\">antes do PR</span><span class=\"est e-rev\">review</span><span class=\"est e-stg\">STG</span><span class=\"est e-prd\">PRD</span><span class=\"est e-ok\">✅</span>"
      + " · faixa vermelha = ⚠ risco (PRD, ordem quebrada, PR de outra pessoa) · <span class=\"mais\">+N</span> = mais passos ou rodadas (passe o mouse) · o nome abre o resumo da demanda"
      + "<br>"
      + (if $mq.heuristica then "ℹ alguma demanda está com o passo da heurística do orq (fila do flow indisponível). " else "" end)
      + "Pessoas em <code>config/pessoas.json</code>.</div>";
      js_quadro);

def paginas($local; $cache; $mq; $cfg; $aviso; $agora; $modo):
  [$local[] | modelo($cache)] as $ms
  | "painel.html\u0000" + indice_quadro($cfg; $mq; [$ms[] | select(.fase == "concluida")] | sort_by(.mudou // "") | reverse; $aviso; $agora; $modo) + "\u0000",
    ($ms[] | .slug as $s | "\(.slug)/resumo.html\u0000" + detalhe($agora; [$mq.demandas[] | select(.slug == $s)] | first // null) + "\u0000");
