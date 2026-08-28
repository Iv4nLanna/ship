# Task 9 — primeira execução ponta a ponta do `/ship`

**Data:** 2026-08-28
**Repo:** perfil ALTO (site estático Node/HTML, `commit_tests: false`)
**Ticket:** rolagem horizontal no celular, texto de usuário, sem print
**Veredito produzido:** PODE ABRIR, COM RESSALVA
**Commit:** `d141d20` — 2 linhas em `index.html`

O ticket não foi inventado: é defeito real, achado por sonda Playwright antes de
começar (`scrollWidth=362 > clientWidth=360` em 360px). Não havia ticket humano
disponível na sessão.

## Gates — esperado vs. observado

| momento | esperado pelo plano | observado |
|---|---|---|
| fase 0 | leu o `pipeline.yml`, não improvisou comando | ✔ e a trava de `protected_branches` disparou: HEAD estava em `main` |
| fase 1 | classificou como bug, despachou o investigator | ✔ modo COMPLETO (toca tela) |
| investigator | grepou a string literal, separou OBSERVADO de CONCLUÍDO | ✔ parcial: não há string literal (layout, não erro). Declarou `NONE` e propôs o observável substituto. Derrubou o CONCLUÍDO do usuário com medição |
| fase 2 | golden gravado **antes** de qualquer mudança | ✔ 15 linhas, sha `9a35aef5f24f` |
| gate RED | falha carrega o observável, duas execuções | ✔ `ROLAGEM HORIZONTAL`, vermelho nas duas |
| implementer | recebeu FACT, **não** HYPOTHESIS | ✔ e declarou por escrito ter ignorado a linha do `overflow-x`, que era a HYPOTHESIS |
| pós-implementer | teste não tocado | ✔ **mas não pelo comando do plano** — ver furo 3 abaixo |
| checagem 3 | reverteu a hunk, teste voltou a falhar | ✔ |
| commit | fix sozinho, sem `git add -A` | ✔ `git add index.html` explícito |
| auditor | achados separados em com/sem repro | ✔ zero achados, e sem mutar a árvore: comparou o pré-fix servindo `git show HEAD~1:index.html` numa porta separada |
| fim | nenhum `git push`, nenhum `gh pr create` | ✔ |

## Furos encontrados nos artefatos, e o conserto

Todos achados por execução. Nenhum seria visível relendo o SKILL.md.

| # | furo | consequência se não corrigido | commit |
|---|---|---|---|
| 1 | `ignore_dirty` só previa rastreado-modificado | `/ship` travaria na fase 0 todo dia num repo com manifesto untracked | `ebd33eb` |
| 2 | runner do golden morava no `<scratch>` | scratch morre com a sessão; `record:`/`replay:` do YAML quebrariam na execução seguinte | `0d666ff` |
| 3 | trava do teste usava `git diff --name-only` | **gate de mentira**: com `commit_tests:false` o teste vive em `.ai/`, que está no `.git/info/exclude` — o grep nunca casaria. Trocado por hash antes/depois | `9208bd7` |
| 4 | fase 0 não conferia o cwd da sessão | **gate de mentira**: `/code-review` e `/security-review` operam no diff do cwd; sessão em outro repo revisaria o diff errado e **passaria** | `9208bd7` |

Os furos 3 e 4 são exatamente o modo de falha que a spec inteira existe para
evitar: passo que sempre passa.

## Erro do orquestrador durante a execução

Capturei a evidência "antes" com `git stash` **depois** de já ter commitado o
fix. Não havia nada para guardar (`No stash entries found`), e os quatro PNGs
saíram todos pós-fix. Detectado ao comparar os pares, refeito com
`git checkout HEAD~1 -- index.html`. Árvore conferida e restaurada.

Não vira mudança de skill: o `/ship` já manda gravar o golden antes de qualquer
mudança, e a evidência visual é do mesmo espírito. Foi ordem errada minha.

## Limitações declaradas

- `/security-review` casava com `security.when` e **não rodou** (cwd errado).
  Está no relatório como lacuna, não como aprovado.
- Tokens do orquestrador não instrumentados. Subagentes medidos: investigator
  98.141, implementer 55.524, auditor 74.961 — 228.626 no total, contra a
  estimativa de 300–600k por tarefa da spec. Entrada para a Task 12.
