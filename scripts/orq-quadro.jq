# Lógica pura do quadro (`orq prs --quadro`): recebe a análise do orq-prs.jq (com a fila do flow
# já cruzada em cada repo) e devolve o markdown do quadro. Uso:
#   jq -r -L scripts 'include "orq-quadro"; quadro($cfg; $locais; $aprovacoes; $opts)' analise.json
# O `orq painel` usa o mesmo cálculo: modelo($cfg; $locais; $aprovacoes) devolve o quadro estruturado.
#   $cfg        — config/pessoas.json
#   $locais     — {slug: {mudou, nota: {texto, em} | null, card: url | null, resumo: texto | null,
#                  stg: {resultado: ok|achados|dispensado, em} | null, segurada: {motivo, em} | null}}
#                  (montado por scripts/orq-locais.sh)
#   $aprovacoes — {"repo#n": true|false}: aprovado_desatualizado só por merge da base (patch-id igual)
#   $opts       — {recados: bool}: os Recados prontos e as Decisões pendentes só saem com --recados
#
# Regras (spec quadro-v2): uma tabela Demanda | Estado no fluxo | Com você? | O que fazer / quem, com
# links do card e dos PRs; Estado = o repo menos avançado; um item por repo na ordem de merge; ⚠ para
# risco de quebrar PRD e para PR de outra pessoa em que o flow aponta você; ℹ para o resto; nota curta;
# ordem com você → esperando outros → em PRD; resumão do resumo.md no fim.

# o prefixo e a língua do plugin instalado (scripts/orq-plugin.sh, exportados por quem chama o jq)
def jp: env.ORQ_JP_PREFIXO // "jp";
def hora: localtime | strftime("%H:%M");
def diames: localtime | strftime("%d/%m");

# progresso rumo a PRD (não é a ORDEM_ESTADOS do flow, que é ordem de atenção)
def RANK: {"0": 0, "1": 0, "2": 1, "3": 2, "4": 2, "4a": 2, "5": 3, "5b": 4, "5c": 4, "6a": 4, "6": 5,
           "6p-r": 5, "6b": 6, "6p": 6, "ORDEM_QUEBRADA": 7, "7b": 7, "7c": 8, "8": 9, "fechado": 10};
def SITUACAO: {"2": "Sem PR / par incompleto", "3": "Em review", "4a": "Em review", "4": "Rodada de review a tratar",
  "5": "Aprovado, falta merjar STG", "5b": "Em STG, falta deploy HML", "6": "Em STG, falta validar",
  "6a": "Correção pendente em STG", "6b": "✅ Validado pelo CS", "6p": "✅ Validado", "ORDEM_QUEBRADA": "⚠ Ordem quebrada",
  "7b": "Em PRD, falta deploy", "7c": "Em PRD, Pipeline rodando", "8": "Em PRD, falta merge-back", "fechado": "✅ Tudo em PRD"};
def FASES: {"nova": "Nova", "investigando": "Investigando", "spec-pronto": "Spec pronto", "aprovado": "Aprovado",
  "implementando": "Implementando", "pr-aberto": "PR aberto", "concluida": "Concluída"};

def nome_repo($cfg): . as $r | ($cfg.repos[$r].curto // $r);
def pessoa_login($cfg): . as $l | ($cfg.logins[$l] // "@\($l)");
def eu($cfg): [$cfg.logins // {} | to_entries[] | select(.value == $cfg.voce) | .key] | first // null;

# "plus-front (bull) #496": a área só quando o repo declara `areas` e o PR não toca todas (nem veio truncado)
def rot_pr($cfg; $prs; $repo; $n):
  ($cfg.repos[$repo].areas // null) as $areas
  | ([$prs[] | select(.repo == $repo and .number == $n)] | first // null) as $p
  | ( if $areas == null or $p == null or (($p.arquivosTotal // 0) > ($p.arquivos // [] | length)) then ""
      else ([$areas | to_entries[] | .key as $k | select(any($p.arquivos[]?; startswith($k))) | .value]) as $a
           | if ($a | length) == 0 or ($a | length) == ($areas | length) then "" else " (\($a | join("+")))" end end ) as $area
  | "\($repo | nome_repo($cfg))\($area) #\($n)" as $t
  | if ($p.url // null) != null then "[\($t)](\($p.url))" else $t end;

def eh_comando: test("^(/|pr-|flow |orq )");
def soHML: test("(?i)\\(\\s*(só HML|so HML|revert)");

# "(parado há N dias)" quando a vez é de outra pessoa (não você) há 2 dias ou mais. `parada` vem da fila do
# flow ("4h", "1d", "3d"); a conta é dela, e o quadro não olha o relógio.
def PARADO_MIN_DIAS: 2;
def parado_txt($cfg; $p; $parada):
  if $p == null or $p == $cfg.voce or $p == "?" or (($parada // "") | test("^[0-9]+d$") | not) then ""
  else ($parada | rtrimstr("d") | tonumber) as $n
    | if $n >= PARADO_MIN_DIAS then " (parado há \($n) dias)" else "" end end;
# um item do Próximo: {repo, pr, pessoa, texto, nivel: "alerta"|"normal"|"info", rank, decisao, segura, fase}
def itens_fila($cfg; $d; $r; $apr; $todas):
  [ $r.fila[] as $it
    | (if $it.acao == "publicar_prod" or ($it.state | IN("6b", "6p", "7b", "7c", "8")) then ($it.prod // $it.hml)
       else ($it.hml // $it.prod) end) as $n
    | ([$d.prs[] | select(.repo == $r.repo and .number == $n) | .anot] | first // "") as $anot
    | rot_pr($cfg; $d.prs; $r.repo; $n) as $rot
    | ($cfg.repos[$r.repo] // {}) as $pr
    | (if ($it.comando // "") | eh_comando then " (`\($it.comando)`)" else "" end) as $cmd
    | if $it.espera.em_espera == true then
        ($it.espera.raizes // []) as $raizes
        | ([$raizes[] | select(.numero) | {repo: (.repo // "" | split("/") | last), n: .numero}
            | . as $x | . + {dono: (if any($d.prs[]; .repo == $x.repo and .number == $x.n) then null
                                     else ([$todas[] | select(.slug != $d.slug and any(.prs[]; .repo == $x.repo and .number == $x.n))] | first // null) end)}]) as $rs
        | ([$rs[] | select(. as $x | any($d.prs[]; .repo == $x.repo and .number == $x.n))] | length > 0) as $interna
        | ([$rs[] | select(.dono != null) | .dono.slug] | unique) as $donos
        | (($it.espera.ambiente // "") | ascii_upcase | test("PRO")) as $prod
        | ([$rs[] | if .dono != null then "da \(.dono.slug) (\(rot_pr($cfg; .dono.prs; .repo; .n)))"
                    else "do \(rot_pr($cfg; $d.prs; .repo; .n))" end] | join(", ")) as $de
        | {repo: $r.repo, pr: $n, rank: ($it.state | RANK[.] // 2), state: $it.state,
           pessoa: (if $interna or ($donos | length) > 0 then null
                    elif $it.espera.cobranca.papel == "autor" then ($it.espera.cobranca.login // "" | pessoa_login($cfg))
                    else ($pr.revisa // "?") end),
           texto: "\($rot) \($it.rotulo // $it.label), ⏸ em Espera \(if $de == "" then "de dependência sem PR" else $de end)\(if $prod then " (PROD)" else " (HML)" end)",
           nivel: (if $prod and ($donos | length) == 0 then "alerta" else "normal" end), decisao: (($rs | length) == 0),
           espera: $rs, esperaDe: $donos, rot: $rot,
           recado: (if $interna or ($donos | length) > 0 then null else "Destravar a Espera de \($rot)" end)}
      elif $it.state == "2" and $it.prod == null and ($anot | soHML) then
        {repo: $r.repo, pr: $n, rank: RANK["4a"], state: "4a", pessoa: ($pr.revisa // "?"), soHML: true,
         texto: "review \($rot)", recado: "Review \($rot), só HML por desenho",
         info: (($anot | gsub("^\\(|\\)$"; "") | sub("^s[óo] HML[;,:]? *"; ""; "i")) as $t
                | "só HML por desenho\(if $t == "" then "" else " (\($t))" end): par incompleto esperado"),
         nivel: "normal"}
      else
        ( if $it.vez.papel == "revisor" then
            if ($it.comando // "") | test("^/deploy") then {p: ($pr.deploya // $pr.merja // "?"), a: "rodar `\($it.comando)` do \($rot)"}
            elif $it.acao == "revisar" or $it.comando == "pr-review" then {p: ($pr.revisa // "?"), a: "review \($rot)\(if ($it.rotulo // "") | test("rodada [2-9]") then " (\($it.rotulo))" else "" end)"}
            elif $it.acao == "publicar_hml" then {p: ($pr.merja // "?"), a: "merjar \($rot) (STG\(if $it.rotulo == "aprovado" then ", aprovado" else "" end))"}
            elif $it.acao == "publicar_prod" then {p: ($pr.merja // "?"), a: "merjar \($rot) (PRD)"}
            else {p: ($pr.revisa // "?"), a: "\($it.label) — \($rot)\($cmd)"} end
          elif $it.acao == "validar" then {p: $cfg.validacao, a: "validar \($rot) em HML\($cmd)"}
          elif $it.acao == "tratar_rodada" then {p: $cfg.voce, a: "tratar a rodada do \($rot)\($cmd)"}
          else {p: $cfg.voce, a: "\($it.label) — \($rot)\($cmd)"} end ) as $q
        # PR aberto por outra pessoa (o autor do GitHub, não o da fila) em que o flow aponta você: ⚠, não "faça"
        | ([$d.prs[] | select(.repo == $r.repo and .number == $n) | .autor] | first // null) as $autorGh
        | if $q.p == $cfg.voce and $autorGh != null and eu($cfg) != null and $autorGh != eu($cfg) then
            ($autorGh | pessoa_login($cfg)) as $dono
            | {repo: $r.repo, pr: $n, rank: ($it.state | RANK[.] // 2), state: $it.state, pessoa: null, alheio: $dono,
               texto: "\($rot), PR de \($dono): o flow aponta \($it.rotulo // $it.label) para você — combinar com \($dono)",
               nivel: "alerta", decisao: false, acao: $it.acao, info: null}
          else
        {repo: $r.repo, pr: $n, rank: ($it.state | RANK[.] // 2), state: $it.state, pessoa: $q.p,
           texto: ($q.a + (parado_txt($cfg; $q.p; $it.parada))),
           nivel: (if ($it.state | IN("7b", "ORDEM_QUEBRADA")) or $it.alerta == true then "alerta" else "normal" end),
           decisao: ($it.state == "ORDEM_QUEBRADA"),
           acao: $it.acao,
           info: (if $apr["\($r.repo)#\($n)"] == true then "aprovação do \($rot) vale: a head só trouxe merge da base" else null end)}
          end
      end ];

# fallback: o passo da heurística do orq-prs, com a pessoa por palavra-chave
def itens_heuristica($cfg; $d; $r):
  ($cfg.repos[$r.repo] // {}) as $pr
  | ([$r.alertas[] | select(.tipo | IN("conflito", "ordem", "ordem-sem-stg", "deploy", "sem-validado"))
      | select(.tipo != "conflito" or .pr.papel == "PRD") | select(.tipo != "deploy" or .amb == "PRD")] | length > 0) as $risco
  | if $r.passo == null then []
    else ($r.passo) as $t
    | [ { repo: $r.repo, pr: null, texto: $t,
          rank: (if $t | test("^aplicar a migração") then 7 elif $t | test("^merjar o PRD") then 6
                 elif $t | test("^validar") then 5 elif $t | test("aprovado: merjar") then 3 else 2 end),
          state: null,
          pessoa: (if $t | test("conflito|ordem quebrada|abrir o PRD|regravar") then $cfg.voce
                   elif $t | test("migração") then ($pr.deploya // $pr.merja // "?")
                   elif $t | test("^validar") then $cfg.validacao
                   elif $t | test("merjar|aprovado") then ($pr.merja // "?") else ($pr.revisa // "?") end),
          nivel: (if $risco then "alerta" else "normal" end),
          decisao: ($t | test("conflito|ordem quebrada")),
          acao: (if $t | test("merjar o PRD") then "publicar_prod" elif $t | test("aprovado: merjar") then "publicar_hml" else null end),
          info: null } ]
    end;

def linha_item: (if .nivel == "alerta" then "⚠ " else "" end)
  + (if .pessoa then "**\(.pessoa):** " else "" end) + .texto;
# itens seguidos da mesma pessoa se juntam: "**Guilherme:** merjar beta #330 · merjar beta #340"
def linhas_juntas: reduce .[] as $x ([]; if length > 0 and .[-1].pessoa == $x.pessoa and $x.pessoa != null
    then .[-1].textos += [$x.texto] else . + [{pessoa: $x.pessoa, textos: [$x.texto]}] end)
  | map((if .pessoa then "**\(.pessoa):** " else "" end) + (.textos | join(" · ")));


# o teste em STG (lição L8), só com a demanda no estado 6: pendente sem registro ou com registro
# mais antigo que o último merge de STG (rodada nova); senão o resultado com a data
def teste_stg($stg; $prs):
  ([$prs[] | select(.papel == "STG" and .state == "MERGED") | .mergedAt // 0] | max // 0) as $ultStg
  | if $stg == null or ($stg.em // 0) < $ultStg then "🧪 teste STG pendente"
    else "🧪 teste STG \({"ok": "✅", "achados": "⚠", "dispensado": "dispensado"}[$stg.resultado] // $stg.resultado) \($stg.em | diames)" end;

# a nota do `orq nota` em uma linha curta: "📝 dd/mm <texto>" (a data do prefixo "dd/mm:" quando há,
# senão a do arquivo), cortada em ~90 caracteres; "(antiga)" quando algo mudou depois dela
def NOTA_MAX: 90;
def corta($n): if length > $n then (.[:$n] | sub(" +[^ ]*$"; "")) + "…" else . end;
def nota_curta($nota; $ultMud):
  ($nota.texto | capture("^(?<d>[0-9]{2}/[0-9]{2})[:.]? *(?<t>.*)$") // {d: ($nota.em | diames), t: $nota.texto}) as $c
  | "📝 \($c.d) \($c.t | corta(NOTA_MAX))\(if $ultMud > $nota.em then " (antiga)" else "" end)";

# a linha do resumão a partir do resumo.md: "## Onde está" (1ª linha) ou a última frase de "## O que foi feito"
def secao($t): [splits("\n## ")] | map(select(test("^(## )?" + $t + " *\n"; "i"))) | first // null
  | if . == null then null else sub("^(## )?[^\n]*\n"; "") | gsub("\n"; " ") | gsub("  +"; " ") | gsub("^ +| +$"; "") end;
def RESUMO_MAX: 200;
def linha_resumo:
  if . == null then null
  else (secao("Onde está")) as $o
    | (if ($o // "") != "" then $o
       else (secao("O que foi feito") // "") | [splits("(?<=[.!?]) +")] | map(select(length > 0)) | last // null end)
    | if . == null then null else corta(RESUMO_MAX) end
  end;

# a seção do painel: segurada (orq segurar, ou tudo em Espera) · pode fechar · com você · o dono do
# primeiro passo (o alerta antes); os outros donos viram selo. Uma seção por demanda.
def secao_vez($cfg):
  ([.itens[] | select(.texto != null)]) as $its
  | (([$its[] | select(.nivel == "alerta")] + $its) | map(select(.pessoa != null)) | first // null) as $p1
  | ( if .segurada != null then {secao: "seg", dono: null}
      elif .fechado then {secao: "fechar", dono: null}
      elif .grupo == 0 then {secao: "voce", dono: $cfg.voce}
      elif ($its | length) > 0 and all($its[]; .espera != null) then {secao: "seg", dono: null}
      elif $p1 == null or $p1.pessoa == "?" then {secao: "outros", dono: null}
      elif $p1.pessoa == $cfg.validacao then {secao: "cs", dono: $p1.pessoa}
      elif $p1.pessoa == $cfg.lider then {secao: "lider", dono: $p1.pessoa}
      else {secao: "pessoa", dono: $p1.pessoa} end ) as $s
  | $s + {outros: ([$its[] | select(.pessoa != null and .pessoa != "?" and .pessoa != $s.dono) | .pessoa]
                   | reduce .[] as $x ([]; if index([$x]) then . else . + [$x] end))};

def demanda($cfg; $loc; $apr; $agora; $todas):
  . as $d
  | ($loc[$d.slug] // {}) as $l
  | ($cfg.ordemMerge // []) as $ordem
  | [ $d.repos[] as $r
      | if $r.falhou then {repo: $r.repo, falha: true, rank: 2, itens: [], infos: ["GitHub não respondeu (\($r.repo | nome_repo($cfg)))"]}
        elif $r.origem == "fila" and ($r.cicloFechado // false) then {repo: $r.repo, rank: RANK.fechado, itens: [], infos: []}
        elif $r.origem == "fila" then
          # o que a fila não cobre e o GitHub mostra: conflito (⚠ só no PRD), ordem quebrada, base estranha
          ([ $r.alertas[] | select(.tipo | IN("conflito", "ordem", "ordem-sem-stg", "base", "erro"))
             | . as $al | rot_pr($cfg; $d.prs; $r.repo; $al.pr.number) as $rot
             | if .tipo == "conflito" and .pr.papel != "PRD" then {info: "\($rot) (STG) em conflito"}
               else {repo: $r.repo, pr: $al.pr.number, rank: 99, pessoa: $cfg.voce, nivel: "alerta", decisao: true,
                     texto: (if .tipo == "conflito" then "resolver o conflito do \($rot) (PRD)" else "\($rot): \(.msg)" end)} end ]) as $extra
          | ((itens_fila($cfg; $d; $r; $apr; $todas)) + [$extra[] | select(.texto)]) as $its
          | ($its + [$extra[] | select(.texto | not)]) as $its
          | {repo: $r.repo, rank: ([$its[].rank] | min // RANK.fechado), state: ([$its[] | {rank, state}] | min_by(.rank) | .state // null),
             itens: $its, infos: ([$its[].info | select(. != null)] + (if $r.filaMotivo then [$r.filaMotivo] else [] end))}
        else
          (itens_heuristica($cfg; $d; $r)) as $its
          | {repo: $r.repo, rank: ([$its[].rank] | min // RANK.fechado), state: null, itens: $its, heur: true,
             infos: (if $r.filaMotivo then ["fila do flow indisponível em \($r.repo | nome_repo($cfg)) — passo pela heurística do orq"] else [] end)}
        end ]
  | sort_by(.repo as $x | ($ordem | index($x)) // 99) as $repos
  # ordem entre repos: PRD de um repo posterior antes do anterior aplicado em PRD = ⚠ (risco de PRD);
  # STG posterior antes do anterior = ℹ (normal). Com a fila, a Espera declarada já cobre o caso.
  | [ range(0; $repos | length) as $i | $repos[$i]
      | . as $cur
      # repo anterior que ainda não chegou a PRD; um repo só com PR só HML por desenho não segura ninguém
      | ([$repos[:$i][] | select(.rank < RANK["7c"] and (.falha | not)
                                 and ((.itens | length) > 0 and all(.itens[]; .soHML == true) | not))] | first // null) as $ant
      | .itens |= map(
          if $ant == null or .espera != null then .
          elif .acao == "publicar_prod" then .nivel = "alerta" | .texto += " (só depois do \($ant.repo | nome_repo($cfg)) aplicado em PRD)"
          elif .acao == "publicar_hml" and $ant.rank < RANK["6"] then .info = "STG do \($cur.repo | nome_repo($cfg)) pode entrar antes do \($ant.repo | nome_repo($cfg))"
          else . end)
      | .infos = ([.itens[].info | select(. != null)] + .infos | unique) ] as $repos
  # o Estado é o do repo menos avançado, sem contar repo só com PR só HML por desenho (quando há outro)
  | ([$repos[] | select((.itens | length) > 0 and all(.itens[]; .soHML == true) | not)]
     | if length > 0 then . else $repos end) as $contam
  | ($contam | map(.rank) | min // null) as $rk
  | ([$contam[] | select(.rank == $rk)] | first // null) as $menos
  | ( if ($d.prs | length) == 0 then (FASES[$d.fase] // $d.fase)
      elif $rk == RANK.fechado then SITUACAO.fechado
      elif $menos.state != null then (SITUACAO[$menos.state] // ([$menos.itens[] | .state] | first) // "Em andamento")
      else ({"1": "Em review", "2": "Em review", "3": "Aprovado, falta merjar STG", "5": "Em STG, falta validar",
             "6": "✅ Validado pelo CS", "7": "Em PRD, falta deploy"}["\($rk)"] // "Em andamento") end ) as $sit
  | ([$repos[].itens[]]) as $itens
  | ( if ($d.prs | length) == 0 then
        (if $d.fase == "spec-pronto" then [{pessoa: $cfg.voce, texto: "aprovar ou ajustar o spec", nivel: "normal", decisao: true}]
         else [{pessoa: $cfg.lider, texto: (FASES[$d.fase] // $d.fase | ascii_downcase), nivel: "normal"}] end)
      else $itens end ) as $itens
  | ($l.nota // null) as $nota
  | ([$d.prs[] | (.mergedAt // 0), (.eventos[]?.at // 0)] + [$l.mudou // 0] | max) as $ultMud
  | (($d.prs | length) > 0 and $rk == RANK.fechado) as $fechado
  | (($nota.texto // "") | test("^decis[aã]o:"; "i")) as $notaDecisao
  | ([$itens[] | select(.texto != null and .pessoa == $cfg.voce)] | length > 0 or $notaDecisao) as $sim
  | ([$itens[] | select(.alheio != null)] | length > 0) as $ver
  | ([$itens[] | select(.texto != null and .pessoa != null and .pessoa != $cfg.voce) | .pessoa]
     | reduce .[] as $x ([]; if index([$x]) then . else . + [$x] end)) as $outros
  | ([$itens[].esperaDe // [] | .[]] | unique) as $esperaDe
  | ( if $sim then "✋ sim" elif $ver then "⚠ ver"
      elif $fechado then "—"
      elif ($outros | length) > 0 then "não — \($outros | join(", "))"
      elif ($esperaDe | length) > 0 then "não — espera \($esperaDe | join(", "))"
      else "não" end ) as $com
  | { slug: $d.slug, fase: $d.fase, rank: (if ($d.prs | length) == 0 then (if $d.fase == "spec-pronto" then -1 else -2 end) else $rk end),
      grupo: (if $sim or $ver then 0 elif $fechado then 2 else 1 end),
      mudou: ($ultMud // 0), situacao: $sit, itens: $itens, comVoce: $com, card: ($l.card // null),
      resumo: ($l.resumo // null | linha_resumo),
      celula: (
        ( [ $itens[] | select(.nivel == "alerta" and .texto != null) | linha_item ]
        + [ $repos[] | [ .itens[] | select(.nivel != "alerta" and .texto != null) ] | sort_by(.pessoa // "")
            | linhas_juntas | select(length > 0) | join(" · ") ] | join(" → ") ) as $p
        # a idade da fila já está no título: o "cache velho" sem falha não se repete em cada linha
        | ( [ $repos[].infos[] | select(test("^fila de [0-9]+ min atrás: cache velho$") | not) | "ℹ \(.)" ] | unique | join(" · ") ) as $i
        | ( if $p == "" and $fechado then "Pode fechar (`orq fechar \($d.slug)`)"
            elif $p == "" and ($d.prs | length) == 0 then ($itens | map(linha_item) | join(" · "))
            else $p end ) as $p
        | [(if $l.segurada then "⏸ segurada\(if ($l.segurada.motivo // "") != "" then ": \($l.segurada.motivo | corta(NOTA_MAX))" else "" end)" else "" end),
           $p, $i, (if ($menos.state // null) == "6" then teste_stg($l.stg // null; $d.prs) else "" end),
           (if $nota then nota_curta($nota; $ultMud) else "" end)]
        | map(select(. != "")) | join(" · ") ),
      nota: $nota, notaDecisao: $notaDecisao,
      # para o painel (spec painel-quadro): a seção por dono da vez e o que a linha mostra
      segurada: ($l.segurada // null), fechado: $fechado, alerta: ([$itens[] | select(.nivel == "alerta")] | length > 0),
      falhou: any($repos[]; .falha == true),
      stg: (if ($menos.state // null) == "6" then teste_stg($l.stg // null; $d.prs) else null end),
      notaCurta: (if $nota then nota_curta($nota; $ultMud) else null end),
      infos: [ $repos[].infos[] | select(test("^fila de [0-9]+ min atrás: cache velho$") | not) ] | unique }
  | . + secao_vez($cfg);

def mudanca_txt($cfg):
  gsub("@(?<l>[A-Za-z0-9_-]+)"; (.l | pessoa_login($cfg)))
  | gsub("(?<r>jaguar-[a-z-]+)#"; ((.r | nome_repo($cfg)) + " #"));

def celula_md: gsub("\\|"; "\\|") | gsub("\n"; " ");

# as demandas do quadro, na ordem dele (com você → esperando outros → em PRD)
def demandas_quadro($cfg; $loc; $apr):
  . as $a
  # os PRs que a fila mostra e o arquivo `prs` não lista entram só para link e autor
  | [ $a.demandas[] | .prs += ($a.extras[.slug] // []) | . as $d
      | demanda($cfg; $loc; $apr; $a.geradoEm; $a.demandas) + {prs: $d.prs} ]
  | sort_by([.grupo, -(.rank), -(.mudou)]);

# a hora da fila do flow (a mais velha usada) e se algum repo caiu na heurística
def fila_idade: [.demandas[].repos[] | select(.origem == "fila" and .filaIdade != null) | .filaIdade] | max // null;
def fila_heur: [.demandas[].repos[] | select(.origem == "heuristica" and .filaMotivo != null)] | length > 0;

# o quadro estruturado, para o `orq painel` (mesmo cálculo do markdown)
def modelo($cfg; $loc; $apr):
  . as $a
  | demandas_quadro($cfg; $loc; $apr) as $ds
  | (fila_idade) as $idade
  | { geradoEm: $a.geradoEm, desde: $a.desde, filaEm: (if $idade != null then $a.geradoEm - $idade * 60 else null end),
      filaIdade: $idade, heuristica: fila_heur,
      mudancas: [($a.mudancas // [])[] | mudanca_txt($cfg)],
      avisos: [[$a.demandas[].repos[].filaAvisos[]?] | unique[]],
      pessoasPendentes: ([$ds[] | .itens[] | select(.texto != null and .pessoa != null and .pessoa != $cfg.voce and .pessoa != $cfg.lider and .pessoa != "?") | .pessoa]
                         | reduce .[] as $x ([]; if index([$x]) then . else . + [$x] end)),
      demandas: $ds };

def quadro($cfg; $loc; $apr; $opts):
  . as $a
  | $a.geradoEm as $agora
  # os PRs que a fila mostra e o arquivo `prs` não lista entram só para link e autor
  | demandas_quadro($cfg; $loc; $apr) as $ds
  | ([$ds[] | .itens[] | select(.texto != null and .pessoa != null and .pessoa != $cfg.voce and .pessoa != $cfg.lider and .pessoa != "?")]) as $pend
  | ([$ds[].itens[] | select(.espera != null) | . as $e | .espera[] | {repo, n, rot: $e.rot}]) as $segura
  | ([$pend[].pessoa] | reduce .[] as $x ([]; if index([$x]) then . else . + [$x] end)) as $pessoas
  | ($a | fila_idade) as $idade
  | ($a | fila_heur) as $heur
  | "# Demandas — \($agora | localtime | strftime("%d/%m %H:%M"))\(if $idade != null then " · fila do flow de \(($agora - $idade * 60) | hora)\(if $idade >= 15 then " (\($idade) min atrás)" else "" end)" else "" end)",
    "",
    ( if $a.desde == null then "Primeira consulta."
      elif ($a.mudancas | length) == 0 then
        "Nada andou desde \($a.desde | hora)\(if ($pessoas | length) > 0 then " — tudo depende de \($pessoas | if length > 1 then (.[:-1] | join(", ")) + " e " + .[-1] else .[0] end)" else "" end)."
      else "Desde \($a.desde | localtime | strftime("%d/%m %H:%M")): " + ($a.mudancas[:3] | map(mudanca_txt($cfg)) | join("; "))
           + (if ($a.mudancas | length) > 3 then " (+\(($a.mudancas | length) - 3))" else "" end) + "." end ),
    "",
    ( if ($ds | length) == 0 then "Nenhuma demanda em voo."
      else
        "| Demanda | Estado no fluxo | Com você? | O que fazer / quem |",
        "|---|---|---|---|",
        ( $ds[] | "| \(if .card then "[\(.slug)](\(.card))" else .slug end) | \(.situacao) | \(.comVoce) | \(.celula | celula_md) |" ),
        "",
        "**Resumão**",
        "",
        ( $ds[] | "- **\(.slug)** — \(.resumo // "(sem resumo.md)")" )
      end ),
    "",
    ( if ($opts.recados // false) and ($pessoas | length) > 0 then
        "**Recados prontos**", "",
        ( $pessoas[] as $p
          | "- **\($p)**",
            ( $ds[] as $d | $d.itens[] | select(.pessoa == $p and .texto != null) | . as $it
              | (.recado // .texto) as $t
              | ([$segura[] | select(.repo == $it.repo and .n == $it.pr) | .rot] | unique) as $sg
              | "  - \($t | (.[:1] | ascii_upcase) + .[1:]) (\($d.slug))\(if ($sg | length) > 0 then ": segura o \($sg | join(", "))" else "" end)" ) ),
        ""
      else empty end ),
    ( if ($opts.recados // false) then
        "**Decisões pendentes suas**", "",
        ( [ $ds[] as $d
            | ( if $d.rank == -1 then "\($d.slug): spec pronto esperando aprovação." else empty end ),
              ( $d.itens[] | select(.decisao == true and .pessoa == $cfg.voce and $d.rank != -1) | "\($d.slug): \(.texto)" ),
              ( $d.itens[] | select(.decisao == true and .espera != null and (.espera | length) == 0) | "\($d.slug): \(.texto) — combinar com quem segura" ),
              ( if $d.notaDecisao then "\($d.slug): \($d.nota.texto | sub("^decis[aã]o: *"; ""; "i"))" else empty end ) ]
          | if length == 0 then "Nenhuma decisão pendente sua agora."
            else to_entries[] | "\(.key + 1). \(.value)" end ),
        ""
      else empty end ),
    ( [ $a.demandas[].repos[].filaAvisos[]? ] | unique[] | "ℹ \(.)" ),
    ( if $heur then "_ℹ marca passo vindo da heurística do orq (fila do flow indisponível); o resto vem da fila do `/\(jp):flow`._"
      else "_Situação e próximo passo vêm da fila do `/\(jp):flow`; pessoas em `config/pessoas.json`; recados e decisões com `--recados`._" end );
