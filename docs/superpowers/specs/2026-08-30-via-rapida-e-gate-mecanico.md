# Via rápida e gate mecânico — decisões e separação do escopo

Data: 2026-08-30
Branch: `feat/ship-fast-lane` (a partir de `feat/ship-pipeline`, `4f8b807`)
Status: implementado e validado por execução (T1–T8, ver seção 6).

## 1. O que já existia (NÃO é desta branch)

Tudo commitado até `4f8b807` permanece intocado:

- Tasks 1–9 do plano `2026-08-28-ship-pipeline.md`: os quatro agentes
  (`investigator`, `planner`, `implementer`, `auditor`), `/ship-init`,
  `/ship`, o gate RED de 3 checagens, o golden master como instrumento de
  primeira classe e a validação ponta a ponta (`run-01`).
- O desenho de capacidade por degraus, o teto de veredito por escrito e o log
  de eventos (`events.jsonl`).
- Tasks 10–12 (migração do `/bugfix`, escada .NET) seguem pendentes — esta
  branch não as toca e não conflita com elas.

## 2. Problema

Custo de token por run é alto porque verificação mecânica era executada por
turno de agente (comandos soltos lidos e interpretados a cada fase), e o
auditor — o subagente mais caro — rodava sempre, mesmo em diffs de risco
baixo. Restrição adicional de operação: os repositórios alvo são de clientes;
nada pode ser instalado neles nem nos servidores — tudo precisa morar no skill
global (`~/.claude/`) ou em `.ai/` (excluído via `.git/info/exclude`).

## 3. Evidência que motiva cada decisão

- **LLM-as-judge não é uniformemente confiável** (RAND 2026; frontier >50% de
  erro em benchmarks de bias; c-CRAB: agentes de review resolvem ~40% e 32%
  dos defeitos perdidos vêm de falta de contexto) → verificação de estado
  **não** deve depender de o modelo lembrar de executar e interpretar.
- **fix-BRT interference** (arXiv 2601.19066) e **SWE-Mutation**
  (arXiv 2605.22175) já eram cobertos pelo desenho de 2026-08-28 e continuam:
  separação teste/fix, RED de 3 checagens, golden master.
- **Multi-agente custa mais sem reduzir wall-clock** (CAID, arXiv 2603.21489)
  e desencorajar teste-por-hábito economiza 32–49% de token (arXiv 2602.07900)
  → o caminho feliz deve minimizar despachos.

## 4. Decisões

### D1 — Travas de estado viram script (`gate.ps1`)

As travas que checam **estado do repositório** (branch protegida, arquivos
protegidos, segredo no diff, tamanho do diff, hash do teste) saem dos comandos
soltos do SKILL.md e viram uma chamada única com exit code binário (`0` passa,
`1` violação, `2` erro de configuração). O SKILL.md continua definindo o
**significado** de cada trava; o script é a **execução**.

- Por quê script e não binário compilado (modelo do pipeline em Go citado na
  discussão): zero toolchain novo, zero instalação no cliente, roda onde o
  Claude Code roda, e é auditável como texto versionado.
- Por que `git push`/`git add -A` ficam como texto: são proibições de **ação**,
  não de estado — não existe checagem posterior que desfaça um push. Script
  para isso seria teatro.
- O parse do `pipeline.yml` é por regex porque o schema é fixo e gerado pelo
  próprio `/ship-init`; um parser de YAML seria dependência nova, e o gate não
  instala nada.
- Compatível com Windows PowerShell 5.1 e PowerShell 7+, sem módulos.

### D2 — Auditor condicional por risco (`audit: on_risk`)

O auditor só roda quando: `audit: always` no YAML; `on_risk` (default) e o
diff toca eixo de alto risco; o golden comparou diferente; ou o diff passou de
`slice_budget.soft`. No resto, a fase é pulada e registrada.

- Por quê: é o subagente mais caro e consultivo por desenho — em prova
  mecânica completa com risco baixo, ele não adiciona evidência, só custo.
- Por que o teto do veredito não muda: pular o auditor é uma decisão de
  **custo**, não de exigência. Via rápida verde vale o mesmo `PODE ABRIR O PR`
  — a exigência de evidência por eixo permanece idêntica.
- `never` existe e exige motivo escrito, no mesmo espírito de qualquer
  `mode: null` do `/ship-init`.

### D3 — Via rápida no relatório e no log

O relatório ganha a linha `auditor: não rodou (via rápida)` e o
`events.jsonl` ganha `via: rapida|completa`. Sem isso, a comparação de custo
entre as duas vias seria estimativa — e o projeto já decidiu (2026-08-28) que
medição não é estimativa.

### D4 — O que deliberadamente NÃO foi feito nesta branch

- **Revert da hunk dentro do script**: é a checagem 3 do gate RED e mexe na
  árvore de trabalho do cliente (`git apply -R` + re-apply). Exige guard
  rails de recuperação que merecem validação própria; o orquestrador já a
  executa corretamente (provado no `run-01`). Fica para uma branch futura.
- **Pre-push hook**: o `gate.ps1` é rodável standalone, mas instalar hook em
  `.git/hooks/` de repo de cliente é uma decisão por repositório, não do
  pipeline. Fica documentado como opção, não como comportamento.
- **Instrumentação do orquestrador** (`tokens.orchestrator`): continua `null`.
  A medição de via no `events.jsonl` (D3) é o pré-requisito; a instrumentação
  em si é trabalho separado.

## 5. Restrição de cliente — como cada peça respeita

| peça | onde mora | rastro no cliente |
|---|---|---|
| `gate.ps1` | skill global | nenhum |
| hash do teste | `.ai/ship/test-hashes.txt` | excluído por `.git/info/exclude` |
| campo `audit:` | `.ai/pipeline.yml` | excluído por `.git/info/exclude` |
| log de eventos | `~/.claude/ship-log/` | nenhum |

## 6. Validação executada

Suíte descartável contra repo de teste real (`gate-test`), Windows PowerShell:

| cenário | esperado | obtido |
|---|---|---|
| sem `pipeline.yml` | 2 | 2 |
| repo limpo, branch livre | 0 | 0 |
| lock do teste | 0 | 0 |
| check do teste intocado | 0 | 0 |
| teste alterado pelo implementer | 1 | 1 |
| `package.json` mexido + segredo no diff | 1 | 1 |
| limpo após faxina | 0 | 0 |
| branch protegida | 1 | 1 |
| fora de repositório | 2 | 2 |

Correção durante a validação: com `ErrorActionPreference=Stop`, o stderr do
`git rev-parse` fora de repo interrompia o script antes do `exit 2` — probe
de repositório roda com EAP `Continue` e restaura depois.

## 7. Como medir se valeu

Rodar `/ship` com o campo `via` preenchido por algumas semanas e comparar, no
`events.jsonl`: tokens por fase nas duas vias e vereditos. Se a via rápida
produzir veredito igual a via completa com custo menor, D2 se sustenta; se
produzir mais correção tardia (`type: feedback` ligado por `run_id`), o gatilho
de risco está perdendo defeito e precisa apertar.
