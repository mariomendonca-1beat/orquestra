# Espelho do revisor: medição

O espelho roda a régua do `jp:pr-review` só do nosso lado, antes de chamar o revisor, e nada vai ao PR
(`prompts/espelho.md`). A medição diz se ele está reduzindo as rodadas de review.

**Onde ficam os dados:** em `demandas/<slug>/medicao-espelho.md`, uma linha por PR. O líder a escreve
quando o revisor responde (evento `review` ou `approved`). A pasta `demandas/` não é versionada porque cita
PRs da empresa. Este arquivo guarda só o método.

Formato da linha:

| data | demanda: PR | espelho (H/M/L) | tratados · ignorados | o revisor abriu Round? | achados do revisor que o espelho viu |
|---|---|---|---|---|---|

**Agregado:** juntar as linhas de todas as demandas (`cat demandas/*/medicao-espelho.md`) e comparar com o
`jp:stats` do usuário (Rounds por Change), remedido com o comando da linha de base da demanda
`review-espelho` (`demandas/review-espelho/baseline-2026-12-17.md`), um repo de cada vez. O `stats` não
separa o efeito do espelho do de outras mudanças do fluxo; as linhas por PR separam.
