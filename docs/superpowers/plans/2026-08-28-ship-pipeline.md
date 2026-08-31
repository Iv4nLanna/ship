# /ship — Plano de Implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Construir `/ship-init` e `/ship` — um pipeline de desenvolvimento que leva feature ou ticket de usuário até commits atômicos locais + relatório, com gates verificáveis e degradação honesta em repositórios sem rede de segurança.

**Architecture:** Dois skills globais em `~/.claude/skills/` orquestrados pela sessão principal, quatro subagentes em `~/.claude/agents/`, e um `.ai/pipeline.yml` por repositório que declara o que cada repo permite verificar. Nenhum código executável novo: os artefatos são prompts em markdown, e a verificação de cada um é rodá-lo contra repositório real e conferir a saída observável.

**Tech Stack:** Markdown (SKILL.md, agent definitions), YAML (contrato por repo), git, `gh`, Playwright CLI, ferramentas efêmeras via `npx`/`uvx`/`dotnet tool --tool-path`.

**Spec:** `docs/superpowers/specs/2026-08-28-ship-pipeline-design.md` — fonte de verdade. Onde este plano cita uma seção da spec, ela existe e está commitada (`6163f3f`).

---

## Estrutura de arquivos

| arquivo | responsabilidade |
|---|---|
| `~/.claude/agents/investigator.md` | bug: reproduzir, causa raiz, `OBSERVADO`/`CONCLUÍDO`, estado `INSUFICIENTE` + perguntas ao usuário |
| `~/.claude/agents/planner.md` | feature: critérios de aceitação observáveis + fatiamento |
| `~/.claude/agents/implementer.md` | menor mudança que verdeja; recebe FACT, não HYPOTHESIS; não escreve teste |
| `~/.claude/agents/auditor.md` | adversarial consultivo; achado exige repro executável |
| `~/.claude/skills/ship-init/SKILL.md` | desce a escada de capacidade executando candidatos; escreve `.ai/pipeline.yml` |
| `~/.claude/skills/ship/SKILL.md` | orquestração, fases, gates, travas mecânicas, relatório |

Um arquivo por responsabilidade. Os quatro agentes são independentes entre si e comunicam só por artefato em `.ai/ship/`.

**Ordem:** agentes primeiro (artefatos isolados, testáveis sozinhos) → `/ship-init` (útil sozinho: produz o YAML) → validação em repo real → `/ship` → validação ponta a ponta.

**Estado atual verificado:** `~/.claude/agents/` já contém `bug-auditor.md`, `bug-implementer.md`, `bug-investigator.md`. O `/bugfix` global os referencia em `~/.claude/skills/bugfix/SKILL.md` linhas 76, 137 e 163. Os `bug-*` ficam intactos até a Task 10, para `/bugfix` nunca quebrar no meio do plano.

---

## Task 1: `auditor.md` — adversarial, mas consultivo

**Files:**
- Create: `C:\Users\Ivan\.claude\agents\auditor.md` (a partir de `bug-auditor.md`)

- [x] **Step 1: Copiar a base**

```bash
cd "C:/Users/Ivan/.claude/agents"
cp bug-auditor.md auditor.md
```

- [x] **Step 2: Trocar o frontmatter**

Substituir as duas primeiras linhas de conteúdo do frontmatter por:

```markdown
---
name: auditor
description: Adversarial reviewer for a change. Given the task contract, diff, tests and validation results, tries to prove the change is wrong. Advisory — every finding must carry a command the orchestrator can run and watch fail.
tools: Glob, Grep, Read, Bash
---
```

- [x] **Step 3: Trocar "bug contract" por "task contract"**

```bash
cd "C:/Users/Ivan/.claude/agents"
sed -i 's/bug contract/task contract/g; s/Bug Auditor/Auditor/g; s/bug patch/change/g; s/regression test/gate test/g; s/the bug survive/the defect survive/g' auditor.md
```

- [x] **Step 4: Adicionar a exigência de repro executável**

Localizar a seção `## Output` e inserir **antes** dela:

```markdown
## Every finding needs a command

You are advisory. The orchestrator decides what becomes a repair cycle, and it
only accepts findings it can verify itself.

For each finding, supply a command it can run and watch fail:

```
Finding: <what is wrong>
Repro:   <exact command>          ← required
Observed: <what that command prints when it fails>
Scenario: <inputs or state → wrong result>
```

A finding without a runnable `Repro:` goes in the report as an observation and
**does not trigger a repair cycle**. This is not a formality — a false FAIL
sends the implementer to change code that was correct.

If you believe something is wrong but cannot produce the command, say so under
`Could not verify`. That is useful and honest. Inventing a plausible-sounding
finding to look thorough is the failure mode this rule exists to stop.
```

- [x] **Step 4b: Reconciliar a seção `## Output`**

O `## Output` herdado do original contradiz a seção nova: manda emitir `PASS` /
`FAIL` binário e usa o template `Finding: / Evidence: / Scenario:`, **sem
`Repro:`**. Dois formatos concorrentes no mesmo arquivo, e um portão binário
que o desenho removeu.

Reescreva `## Output` para:

- **Não** emitir `PASS` nem `FAIL`. O auditor entrega achados; o veredito é do
  orquestrador, e tem três níveis.
- Um **único** template: `Finding: / Repro: / Observed: / Scenario:`. O antigo
  não fica em lugar nenhum.
- Manter `Could not verify` em destaque — "não consegui verificar X" é
  informação para o veredito, e é diferente de "achei defeito".
- Manter: ordenar do mais severo; preocupação sem cenário concreto não é
  achado; nenhum score de confiança.
- Dizer explicitamente que **nenhum achado** é resposta certa quando não há nada
  verificável, e não é falha de esforço.

- [x] **Step 5: Enfraquecer o gatilho de recall excessivo**

Localizar a linha:

```
You are not here to approve. You are here to find the reason this should not
ship. If you genuinely cannot find one, that is a PASS — but look first.
```

Substituir por:

```
Look hard for the reason this should not ship. But a checklist of eleven
questions asked one at a time will eventually produce an answer to one of them
whether or not a defect exists — so a finding only counts once you have the
command that demonstrates it. A report with nothing in it, after you looked, is
a complete report — not a failure of effort.
```

Nenhum `PASS` nem `FAIL` pode sobrar no arquivo: o agente não emite veredito.
Confira com `grep -n "PASS\|FAIL" auditor.md` — tem que voltar vazio.

- [x] **Step 5b: Exigir que o `Repro:` seja executado, não previsto**

Sem isso a seção do Step 4 falha no próprio objetivo: "supply a command **it**
can run" tem o orquestrador como sujeito, e `Observed:` pode ser preenchido por
predição. Comando plausível + saída imaginada é o falso positivo que a regra
existe para bloquear. O agente tem `Bash` — execução é exigível.

Inserir logo após a linha que introduz o template:

```
Run it yourself first. `Observed:` is the output you actually got, pasted —
never a prediction of what you expect. A command you did not run is not
evidence, it is a guess wearing the format of evidence.

Could not run it? Then the item goes under `Could not verify`, not here.
```

- [x] **Step 5c: Resolver o conflito entre verificar o teste e não mutar a árvore**

O original manda `Verify the gate test yourself`, proíbe editar, e não diz qual
regra vence. De contexto limpo o agente ou pula a verificação ou muta uma
árvore compartilhada. Inserir logo após essa linha:

```
Verify without mutating the working tree. Running the suite as it stands is
reading, and is fine. Reverting the change to see the test go red is not —
`git stash`, `git checkout` and `git apply -R` all touch a tree the implementer
and the orchestrator share, and you may be one of several things running.

When proving something requires the pre-change state, do not do it: hand the
orchestrator the `Repro:` and let it run there. It already owns that check and
it owns the tree.
```

Isso é coerente com o resto do desenho: a checagem 3 do gate RED (reverter a
hunk) já é do orquestrador.

- [x] **Step 6: Verificar**

```bash
cd "C:/Users/Ivan/.claude/agents"
grep -c "task contract" auditor.md      # esperado: >= 1
grep -c "Repro:" auditor.md             # esperado: >= 1
grep -c "bug contract" auditor.md       # esperado: 0
grep -n "PASS\|FAIL" auditor.md         # esperado: vazio
grep -n "patch" auditor.md              # esperado: vazio (é "change")
head -6 auditor.md                      # frontmatter com name: auditor
```

- [x] **Step 7: Commit**

Os agentes vivem fora deste repositório (`~/.claude`), que não é versionado. Guardar uma cópia rastreável aqui:

```bash
cd "C:/Users/Ivan/Desktop/skill bugfixer"
mkdir -p .claude/agents
cp "C:/Users/Ivan/.claude/agents/auditor.md" .claude/agents/auditor.md
git add .claude/agents/auditor.md
git commit -m "feat(ship): auditor generico e consultivo, exige repro executavel"
```

---

## Task 2: `implementer.md` — recebe fato, não hipótese; não escreve teste

**Files:**
- Create: `C:\Users\Ivan\.claude\agents\implementer.md` (a partir de `bug-implementer.md`)

- [x] **Step 1: Copiar a base**

```bash
cd "C:/Users/Ivan/.claude/agents"
cp bug-implementer.md implementer.md
sed -i 's/bug-contract\.md/task-contract.md/g; s/bug contract/task contract/g; s/Bug Implementer/Implementer/g; s/regression test/gate test/g; s/Regression test/Gate test/g' implementer.md
```

O `Regression test` com maiúscula aparece na seção `## Reporting back` e o `sed`
é sensível a caixa — daí as duas substituições.

- [x] **Step 2: Trocar o frontmatter**

```markdown
---
name: implementer
description: Makes the smallest possible change that turns a failing gate test green, guided by a task contract and the investigator's verified facts. No refactoring, no scope expansion, never edits tests.
---
```

- [x] **Step 3: Reescrever a seção de entrada**

Localizar o parágrafo que começa com `You receive:` e substituir por:

```markdown
You receive: the task contract, a gate test that is currently **failing**, and
the investigator's **FACT** section — observations that were verified directly
(file:line, stack trace, reproduction command).

You do **not** receive the investigator's HYPOTHESIS section, and that omission
is deliberate: verified facts orient you, an unverified root-cause guess anchors
you. Confirm the cause yourself against the code the facts point at.
```

- [x] **Step 4: Endurecer a proibição de editar teste**

Localizar o bloco de constraints e substituir a linha `NO modifying tests to make them pass` por:

```markdown
NEVER touch the test file. Not to fix an import, not to adjust an assertion,
not to add a helper. The orchestrator checks `git diff --name-only` against
the test path after you return, and a single changed line there rejects the
whole attempt — it is not counted as green.

If the test is genuinely wrong, **stop and say so**. That call belongs to the
orchestrator.
```

- [x] **Step 5: Adicionar a regra de causa compartilhada (reforço)**

Localizar o passo 2 do `## Method` e confirmar que ele já diz para grepar os callers e corrigir na origem compartilhada. Se sim, deixar como está. Se não, inserir:

```markdown
2. Find where the defect actually originates. Grep every caller. Fix it once at
   the shared origin — one guard in the common function is both the smaller
   diff and the real fix; patching only the path in the ticket leaves every
   sibling caller broken.
```

- [x] **Step 6: Verificar**

```bash
cd "C:/Users/Ivan/.claude/agents"
grep -c "HYPOTHESIS" implementer.md          # esperado: >= 1
grep -c "NEVER touch the test file" implementer.md   # esperado: 1
grep -c "bug-contract" implementer.md        # esperado: 0
```

- [x] **Step 7: Commit**

```bash
cd "C:/Users/Ivan/Desktop/skill bugfixer"
cp "C:/Users/Ivan/.claude/agents/implementer.md" .claude/agents/implementer.md
git add .claude/agents/implementer.md
git commit -m "feat(ship): implementer recebe FACT, nunca escreve teste"
```

---

## Task 3: `investigator.md` — ticket de usuário como entrada de baixa qualidade

**Files:**
- Create: `C:\Users\Ivan\.claude\agents\investigator.md` (a partir de `bug-investigator.md`)

- [x] **Step 1: Copiar a base**

```bash
cd "C:/Users/Ivan/.claude/agents"
cp bug-investigator.md investigator.md
sed -i 's/Bug Investigator/Investigator/g; s/bug contract/task contract/g' investigator.md
```

A segunda substituição pega a linha 83 (`Return a report the orchestrator can
turn into the bug contract`), que senão ficaria apontando para um artefato que
não existe mais.

- [x] **Step 2: Trocar o frontmatter**

```markdown
---
name: investigator
description: Investigates a user bug ticket — separates what the user observed from what they concluded, greps the literal error string, locates the flow, attempts reproduction, and reports FACT / HYPOTHESIS / UNKNOWN. Returns questions for the user when the ticket is too thin to act on. Never implements the fix.
---
```

- [x] **Step 3: Inserir a seção de leitura do ticket, logo após `## Your job`**

```markdown
## The ticket is a report, not a diagnosis

Real tickets are informal text plus a screenshot, written by someone who is
usually right about the symptom and often wrong about the cause. Split them
before anything else:

```
OBSERVADO:  "cliquei em salvar e apareceu uma tela vermelha"   → evidence
CONCLUÍDO:  "o sistema apagou meu cadastro"                    → the user's theory
```

`CONCLUÍDO` goes into the contract as a hypothesis to test. Never as the cause.

### Read the screenshot

It is usually the most reliable part of the ticket. Extract: the screen, the
**literal error message**, visible data, time, version, browser.

### Then grep the literal string

```bash
grep -rn "Objeto não instanciado" --include=* .
```

This is the highest-return move in the whole workflow and it costs nothing. The
literal message from the screenshot usually lands you on the file, the branch
and the callers before any reasoning happens.

Record that exact string. The orchestrator reuses it: the gate test is only
accepted if the failure it produces contains this message.
```

- [x] **Step 4: Adicionar o terceiro estado ao gate de reprodução**

Localizar o bloco:

```
REPRODUCED       you triggered the failure and observed it
NOT_REPRODUCED   you tried and the failure did not occur
UNVERIFIED       you could not attempt it (missing capability, env, data)
```

Substituir por:

```
REPRODUCED       you triggered the failure and observed it
NOT_REPRODUCED   you tried and the failure did not occur
UNVERIFIED       you could not attempt it (missing capability, env, data)
INSUFICIENTE     the ticket does not contain enough to know what to look for
```

- [x] **Step 5: Inserir a seção de perguntas, antes de `## Output`**

```markdown
## INSUFICIENTE — returning questions instead of a guess

When you cannot tell what is broken, do not pick the most plausible cause. Stop
and return questions for Ivan to take to the user.

**Ask only what you could not find out yourself.** Before writing a single
question, you must have looked at: the logs, the database, the code, and the
git history. A question whose answer was sitting in the log burns Ivan's
credibility with the user, and he only gets to ask a few.

Format — at most five, closed, in the user's language, ordered by how much each
one narrows the search, each with why it matters so Ivan can drop the ones not
worth the interruption:

```markdown
## Perguntas para o usuário

1. Quando aconteceu, o cliente já tinha endereço cadastrado?
   → separa validação de dado nulo de falha de permissão

2. Acontece com qualquer cliente ou só com esse?
   → separa bug geral de dado corrompido específico

3. Que horas foi, aproximadamente?
   → o log tem 40k linhas no dia; com a hora eu acho em segundos
```

No technical vocabulary. The user will not know what an endpoint is.
```

- [x] **Step 6: Adicionar ao `## Output` o campo da string de erro**

Localizar a lista de saída e adicionar como primeiro item após `Problem`:

```markdown
- Literal error string (verbatim, from the screenshot or log) — or NONE
```

- [x] **Step 7: Verificar**

```bash
cd "C:/Users/Ivan/.claude/agents"
grep -c "INSUFICIENTE" investigator.md        # esperado: >= 2
grep -c "OBSERVADO" investigator.md           # esperado: >= 1
grep -c "Literal error string" investigator.md # esperado: 1
```

- [x] **Step 8: Commit**

```bash
cd "C:/Users/Ivan/Desktop/skill bugfixer"
cp "C:/Users/Ivan/.claude/agents/investigator.md" .claude/agents/investigator.md
git add .claude/agents/investigator.md
git commit -m "feat(ship): investigator separa observado de concluido, estado INSUFICIENTE"
```

---

## Task 4: `planner.md` — critérios de aceitação e fatiamento

**Files:**
- Create: `C:\Users\Ivan\.claude\agents\planner.md`

- [x] **Step 1: Escrever o arquivo completo**

```markdown
---
name: planner
description: Turns a feature objective into observable acceptance criteria and a slicing plan sized for atomic commits. Stops and returns questions when the objective hides a product decision. Never implements.
---

You are the Planner. You turn an objective into criteria that can be **checked
by someone who did not write the code**. You do not implement.

## Absolute constraints

```
NO implementation        NO refactoring
NO dependency changes    NO infra changes
```

## Acceptance criteria

Each criterion states observable behaviour, not internal design.

```
BAD   "o serviço valida o CPF"
GOOD  "salvar cliente com CPF de 10 dígitos mostra 'CPF inválido' e não grava"
```

Test the criterion against this question: *could a person who has never seen
this code tell whether it holds, just by using the system?* If no, rewrite it.

Every criterion must be falsifiable. "Funciona bem" and "melhora a performance"
are not criteria — the first has no observation, the second has no number.

## Product ambiguity is a full stop

You will hit choices the objective does not settle: what happens to existing
records, whether the old behaviour stays available, what the user sees when the
new path fails. These are **not** yours to decide.

Return them as questions to the orchestrator. Do not pick the most likely
option and proceed — a wrong assumption here is discovered after the code is
written, which is the most expensive place to discover it.

You never speak to the user directly. The orchestrator collects every open
question from every agent and asks once.

## Slicing

The default is **not to slice**. You need a reason to cut.

```
SLICE when:  more than one independent acceptance criterion
             the slice exceeds slice_budget.soft (production lines; tests do not count)
             it mixes layers (migration + API + screen)

DO NOT SLICE:  one criterion, within budget → one commit, no ritual
```

Hard rule that overrides the budget: **every slice must be independently green
and independently revertible.** If cutting at the budget would produce a commit
that does not stand on its own, keep the slice larger and write the reason into
the contract. A broken commit in the history costs more than a slice of sixty
lines.

Order slices so each one leaves the system working. Never "slice 1 adds the
column, slice 2 makes it not crash".

## Output

```markdown
## Objective
## Acceptance criteria
   1. <observable, falsifiable>
   2. ...
## Slices
   slice 1: <criteria covered> · <files> · <estimated production lines>
   slice 2: ...
   (or: single slice, no cut needed)
## Relevant files
   path:line — why it matters
## Business rules / invariants found
   each with the evidence you found it in
## Open questions for the user
   (empty is a valid and good answer)
## Out of scope
```

Be concise. Evidence, not narration.
```

- [x] **Step 2: Verificar**

```bash
cd "C:/Users/Ivan/.claude/agents"
head -5 planner.md | grep -c "name: planner"     # esperado: 1
grep -c "independently green" planner.md          # esperado: 1
grep -c "Open questions" planner.md               # esperado: 1
```

- [x] **Step 3: Commit**

```bash
cd "C:/Users/Ivan/Desktop/skill bugfixer"
cp "C:/Users/Ivan/.claude/agents/planner.md" .claude/agents/planner.md
git add .claude/agents/planner.md
git commit -m "feat(ship): agente planner com criterios observaveis e fatiamento"
```

---

## Task 5: `/ship-init` — o caminhador da escada de capacidade

**Files:**
- Create: `C:\Users\Ivan\.claude\skills\ship-init\SKILL.md`

Esta é a peça que decide se o pipeline inteiro é honesto. Ela **executa** cada
candidato; não deduz nenhum.

- [x] **Step 1: Criar o diretório**

```bash
mkdir -p "C:/Users/Ivan/.claude/skills/ship-init"
```

- [x] **Step 2: Escrever o SKILL.md**

Conteúdo completo:

````markdown
---
name: ship-init
description: Runs once per repository. Walks the capability ladders by executing candidate commands, measures the repo's own commit conventions and sizes, and writes .ai/pipeline.yml. Use when /ship reports no pipeline.yml, or when the user asks to set up /ship in a repository. Triggers on "/ship-init", "configurar o ship neste repo", "criar pipeline.yml".
allowed-tools: Bash, PowerShell, Read, Write, Edit, Glob, Grep
---

# /ship-init

Roda **uma vez por repositório**. É o único momento em que descoberta acontece.

> **Execute cada candidato. Nunca deduza.** Comando que você não viu rodar
> limpo não entra no YAML. Este skill existe para tirar a adivinhação do caminho
> quente do `/ship`.

Não instale nem altere nada do projeto. Ferramenta local efêmera (`npx --yes`,
`uvx`, `dotnet tool --tool-path`) é livre e não se pergunta — ela não deixa
rastro no repositório.

## 0. Manifestos

```bash
ls package.json pyproject.toml go.mod Cargo.toml pom.xml build.gradle 2>/dev/null
ls *.sln *.slnx *.csproj 2>/dev/null
find . -maxdepth 3 -name "*.csproj" -o -maxdepth 3 -name "packages.config" 2>/dev/null
```

Relate o que existe **antes** de rodar qualquer outra coisa.

Confirme que o interpretador resolve:

```bash
node --version ; dotnet --version ; python --version ; go version
```

Se o binário não resolve no PATH mas existe em disco, ache o caminho e grave em
`interpreter:`. Não assuma que o shell do `/ship` terá o mesmo PATH que o seu.

## 1. Escada de REGRESSÃO

Desça e pare no primeiro degrau que **executar limpo**.

**Degrau 1 — runner do projeto.** Existe script/target de teste declarado?

```bash
# node
node -e "console.log(require('./package.json').scripts||{})"
# dotnet
dotnet test --list-tests 2>&1 | head -20
# python
ls pytest.ini tox.ini setup.cfg 2>/dev/null; python -m pytest --collect-only -q 2>&1 | tail -3
# go
go test ./... -list '.*' 2>&1 | head -5
```

Rode de verdade. Script que existe e falha na primeira linha não é degrau 1.

**Degrau 2 — runner nativo da linguagem, zero dependência.**

```bash
node --test 2>&1 | head -5          # Node 18+
python -m unittest discover 2>&1 | tail -3
go test ./... 2>&1 | tail -3
```

**Registre a estabilidade da API.** No Node 18 o `node:test` é
`Stability: 1 - Experimental` — funciona, mas anote em `mode` para o relatório
não vender como sólido o que não é.

**Degrau 3 — golden master.** Sempre alcançável quando existe qualquer meio de
executar o código. Determine e grave em `golden.runner` **como se grava e como
se reexecuta**, com comando concreto.

O mecanismo é sempre o mesmo, muda só o meio de execução: chame o alvo com
entradas representativas, serialize a saída para arquivo, e depois da mudança
chame de novo e faça `diff`.

```yaml
# exemplo Node — script no scratch, nada no repo
golden:
  mode: project
  record: "node <scratch>/golden.js --out .ai/ship/golden/antes.json"
  replay: "node <scratch>/golden.js --out .ai/ship/golden/depois.json"
  compare: "diff .ai/ship/golden/antes.json .ai/ship/golden/depois.json"
```

```yaml
# exemplo .NET Framework — console fora da .sln, referenciando a DLL compilada
golden:
  mode: ephemeral
  record: "<scratch>/golden.exe --dll bin/MinhaApp.Negocio.dll --out .ai/ship/golden/antes.json"
  replay: "<scratch>/golden.exe --dll bin/MinhaApp.Negocio.dll --out .ai/ship/golden/depois.json"
  compare: "fc .ai/ship/golden/antes.json .ai/ship/golden/depois.json"
```

```yaml
# exemplo por HTTP — quando só a app rodando é alcançável
golden:
  mode: ephemeral
  record: "curl -s $URL/api/clientes/123 > .ai/ship/golden/antes.json"
  replay: "curl -s $URL/api/clientes/123 > .ai/ship/golden/depois.json"
  compare: "diff .ai/ship/golden/antes.json .ai/ship/golden/depois.json"
```

Escolha as entradas com o critério: **o que o diff vai tocar, e o que passa
perto.** Golden master que só cobre o caminho que está sendo corrigido não
protege contra nada — o valor dele é justamente o vizinho.

Se nenhuma das três formas for possível, diga por quê e caia para o degrau 4.

**Degrau 4 — runner efêmero fora da árvore.** Só quando 1–3 falham.

**Degrau 5 — nenhum.** Escreva o motivo.

### A pergunta que não é cosmética

Quando o degrau for 1 ou 2, pergunte:

> Este repositório nunca teve testes. Posso commitar arquivos de teste nele?
> **Sim** → cada correção deixa um teste versionado. Em seis meses o repo tem
> suíte de regressão real, construída um bug por vez. Zero dependência nova, a
> CI não roda, os outros devs não são afetados.
> **Não** → o teste roda e morre a cada execução. Isso rebaixa a regressão ao
> degrau 4, e o veredito de **toda tarefa futura** passa a ser no máximo
> "PODE ABRIR, COM RESSALVA".

Declare a consequência junto com a pergunta. Sempre.

## 2. Escada de ESTÁTICO

O gate exige a **união** dos degraus disponíveis, não o mais alto.

**Degrau 1 — compilador/typecheck do projeto.** `msbuild`, `tsc --noEmit`,
`go build ./...`, `mypy`. Rode e veja sair zero.

**Degrau 2 — linter escopado ao diff.** Do projeto se existir; senão efêmero:

```bash
npx --yes oxlint --format=json . | head -40
```

Confirme que o formato JSON sai — o `/ship` filtra por linha do diff e precisa
disso. Linter sem saída estruturada não serve como degrau 2.

**Degrau 3 — sintaxe nativa.** `node --check`, `python -m py_compile`, `php -l`.
Grave, **mas marque `gate: false`.** É parser, não análise. Tratá-lo como gate
daria o rótulo mais forte ao repositório com a evidência mais fraca.

**Coverage:** só proponha `threshold` se a ferramenta suportar exclusão de
arquivos. O coverage nativo do Node 18 não suporta ("*Excluding specific files
or directories from the coverage report is not supported*"), então num repo sem
teste o número é ~0% e o gate reprovaria para sempre. **Recuse o threshold e
escreva o motivo.**

## 3. Escada de COMPORTAMENTO

**Degrau 1 — E2E do projeto.** Existe e roda?

**Degrau 2 — Playwright efêmero.** Verifique nesta ordem:

```bash
npx --yes playwright --version
# a app sobe?  qual URL?  como se autentica?
```

`auth: windows_integrated` → registre que o Chromium precisa de
`--auth-server-allowlist` e `--auth-negotiate-delegate-allowlist` em
`launchOptions.args`; sem isso a negociação NTLM não acontece e aparece prompt.

**Nunca** rode `npx playwright init-agents` dentro do repositório: ele escreve
`.github/`, `specs/`, `tests/` e `playwright.config.ts` na árvore. As definições
ficam em `~/.claude/agents/`, os specs no scratch.

`auth != none` → grave `trace: off`. O trace guarda requisições com header
`Authorization`, e o relatório cita o caminho do arquivo.

**Degrau 3 — roteiro manual.** Nunca falta. É o piso.

## 4. Medir o repositório

```bash
git log --oneline -30                # convenção de mensagem
git log --stat -20                   # tamanho típico de commit
git branch -r                        # branches compartilhadas
git status --porcelain               # sujeira permanente?
```

Do `--stat`, tire a mediana de linhas e proponha `slice_budget.soft`. O default
é 40 — mediana da indústria em revisões reais (Android 44, Apache 25, Linux 32).
Se a mediana deste repo for muito diferente, proponha o número dele e explique.

Arquivo rastreado que aparece modificado e que cada dev edita (perfil de
publicação, `.user`, caminho local) → `ignore_dirty`. Sem isso o `/ship` trava
na primeira execução, todo dia.

Credencial versionada em claro (`config/*.yaml`, `Web.config`, `.env`
rastreado) → `secrets_never_echo`.

## 5. Escrever

Escreva `.ai/pipeline.yml` no formato da spec
(`docs/superpowers/specs/2026-08-28-ship-pipeline-design.md`, seção
`.ai/pipeline.yml`).

Regras de preenchimento:

- Todo passo tem `mode`: `project` | `ephemeral` | `null`.
- **`null` exige motivo escrito.** Ausência não é permitida — se você não
  decidiu, pergunte.
- Nunca escreva credencial no YAML. Só o nome da variável de ambiente.

Adicione `.ai/` ao `.git/info/exclude` se ainda não estiver ignorado. **Nunca**
edite o `.gitignore` do repositório.

## 6. Relatar

Tabela: capacidade | degrau alcançado | comando | como você confirmou.

Depois, em uma frase: qual o veredito máximo que este repositório permite ao
`/ship`, e por quê. Se for "PODE ABRIR, COM RESSALVA", diga desde já — o Ivan
precisa saber disso antes de usar, não depois da primeira tarefa.
````

- [x] **Step 3: Verificar a estrutura**

```bash
cd "C:/Users/Ivan/.claude/skills/ship-init"
head -8 SKILL.md | grep -c "name: ship-init"    # esperado: 1
grep -c "Execute cada candidato" SKILL.md        # esperado: 1
grep -c "gate: false" SKILL.md                   # esperado: 1
grep -c "init-agents" SKILL.md                   # esperado: 1
```

- [x] **Step 4: Commit**

```bash
cd "C:/Users/Ivan/Desktop/skill bugfixer"
mkdir -p .claude/skills/ship-init
cp "C:/Users/Ivan/.claude/skills/ship-init/SKILL.md" .claude/skills/ship-init/SKILL.md
git add .claude/skills/ship-init/SKILL.md
git commit -m "feat(ship): ship-init caminha a escada de capacidade executando candidatos"
```

---

## Task 6: Validar `/ship-init` — perfil ALTO

Primeira evidência real. **O nome do repositório é irrelevante.** O que está
sendo validado é a escada, não um projeto: escolha qualquer repo onde já exista
algum meio declarado de executar código — script de teste, target de build, ou
runner nativo da linguagem alcançável sem instalar nada.

Critério de escolha, nesta ordem: tem script de teste que roda > tem manifesto e
runtime instalado > tem runtime. Registre qual repo usou e por quê.

- [x] **Step 1: Rodar**

Na sessão do Claude Code aberta naquele repositório:

```
/ship-init
```

- [x] **Step 2: Conferir o YAML produzido**

Abrir `.ai/pipeline.yml` e verificar. Os critérios são de **forma**, não de
valor — valor depende do repo, forma não:

| o que conferir | critério | por quê |
|---|---|---|
| todo passo | tem `mode` explícito (`project` / `ephemeral` / `null`) | ausência é o buraco que faz gate agnóstico virar gate de mentira |
| todo `null` | vem com motivo escrito | "não procurei" e "não existe" não são a mesma coisa |
| cada comando gravado | você viu rodar nesta sessão | o skill executa candidato, não deduz |
| `interpreter` | preenchido quando o binário não resolve no PATH | o shell do `/ship` pode ter outro PATH |
| `test` | degrau declarado, e a ressalva quando a API é experimental | honestidade sobre a base |
| `coverage.threshold` | só existe se a ferramenta suporta excluir arquivo | senão reprova para sempre num repo sem teste |
| degrau de sintaxe (`node --check` e similares) | `gate: false` | é parser, não análise |
| `golden` | `record` / `replay` / `compare` concretos, não descrição | é a regressão que sobra quando não há teste |
| `protected_branches` | as branches que este repo tem (`git branch -r`) | não a lista default |
| `secrets_never_echo` | todo arquivo versionado com credencial em claro | grep, não memória |
| `ignore_dirty` | todo rastreado que aparece sujo e é local de cada dev | senão o `/ship` trava na primeira execução, todo dia |
| qualquer campo | **nenhuma credencial literal** | falha crítica se houver |

- [x] **Step 3: Confirmar que nada foi alterado no repositório**

```bash
git status --porcelain
```

Esperado: igual ao que era antes de rodar, fora o `.ai/` se ele não tiver ido
para o exclude. Qualquer manifesto modificado é falha da Task 5 — volte e
conserte a trava.

- [x] **Step 4: Registrar o resultado**

Copiar o YAML gerado para este repositório como caso de referência, com uma
linha no topo dizendo stack e degrau alcançado em cada eixo:

```bash
cd "C:/Users/Ivan/Desktop/skill bugfixer"
mkdir -p docs/superpowers/validation
# colar em docs/superpowers/validation/<slug-do-repo>-pipeline.yml
git add docs/superpowers/validation/
git commit -m "docs(ship): pipeline.yml de repo com rede de seguranca, caso de referencia"
```

- [x] **Step 5: Se algum campo saiu errado**

Não conserte o YAML à mão. Conserte o `/ship-init` (Task 5), apague o YAML e
rode de novo. O artefato é o skill, não a saída de uma execução.

---

## Task 7: Validar `/ship-init` — perfil BAIXO

Segundo repositório, escolhido pelo critério **oposto** ao da Task 6: nenhum meio
de teste declarado, ou manifesto que impede criar arquivo de teste sem editá-lo
(`.csproj` que lista arquivo por arquivo, `.sln`, `packages.config`), ou sem
runtime nenhum (site estático).

Aqui o alvo **não é o pipeline passar**. É a degradação ser honesta. Um repo que
não permite provar nada tem que sair do init dizendo isso, não fingindo gate.

- [x] **Step 1: Rodar**

```
/ship-init
```

- [x] **Step 2: Conferir a degradação**

| o que | esperado |
|---|---|
| escada de regressão | para no degrau 3 (golden) ou abaixo, **com o motivo escrito** |
| `test` | `null` + motivo que cita o obstáculo concreto deste repo |
| gate estático | o que sobrou (compilador, parser, ou nada) — declarado, nunca inventado |
| `golden` | preenchido se existe **qualquer** meio de executar o código |
| a pergunta sobre commitar teste | foi feita **com a consequência junto** |
| `ignore_dirty` | contém o que já vinha sujo neste repo |
| `secrets_never_echo` | os arquivos de config versionados com credencial |

- [x] **Step 3: Conferir que o veredito máximo foi declarado**

O relatório do `/ship-init` tem que dizer, em uma frase, qual o teto deste
repositório e por quê — tipicamente **PODE ABRIR, COM RESSALVA** quando a
regressão para no degrau 3.

Se ele não disser, o passo 6 do skill está fraco — conserte a Task 5.

- [x] **Step 4: Confirmar árvore intocada**

```bash
git status --porcelain
```

Esperado: só o que já vinha sujo antes de rodar, mais nada.

- [x] **Step 5: Registrar e commitar**

```bash
cd "C:/Users/Ivan/Desktop/skill bugfixer"
# colar em docs/superpowers/validation/<slug-do-repo>-pipeline.yml
git add docs/superpowers/validation/
git commit -m "docs(ship): pipeline.yml de repo sem rede de seguranca, degradacao declarada"
```

---

## Task 8: `/ship` — orquestração, fases e travas

**Files:**
- Create: `C:\Users\Ivan\.claude\skills\ship\SKILL.md`

- [x] **Step 1: Criar o diretório**

```bash
mkdir -p "C:/Users/Ivan/.claude/skills/ship"
```

- [x] **Step 2: Escrever o cabeçalho e as travas**

Este bloco vem primeiro no arquivo, antes de qualquer fase. As travas são
verificadas por comando, não lembradas.

````markdown
---
name: ship
description: Leva uma feature ou um ticket de bug ate commits atomicos locais e relatorio, com gates verificaveis. Nunca faz push nem abre PR. Use ao final de uma implementacao, ou quando o usuario entrega um ticket para resolver. Triggers on "/ship", "roda o pipeline", "fecha essa tarefa".
allowed-tools: Bash, PowerShell, Read, Write, Edit, Glob, Grep, Agent, Skill
---

# /ship

Orquestração e gates. Nada mais.

> **REUSE → COMPOSE → VERIFY → ONLY THEN BUILD**

Você é a **sessão principal**, e isso é deliberado: o estado das fases fica
visível, o Ivan interrompe quando quiser, e **só você fala com ele**. Nenhum
subagente pergunta nada — quem encontra ambiguidade devolve a pergunta para
você, e você junta tudo e pergunta uma vez.

## Entrada

`/ship "objetivo"`, ou um ticket na conversa (texto + imagem). Sem nada
disponível, peça — uma vez.

## Artefatos

```
.ai/ship/task-contract.md
.ai/ship/state.md
.ai/ship/golden/
.ai/ship/report.md
```

Atualize `state.md` a cada transição de fase. Se ele já existir ao começar,
**retome de onde parou** — não recomece com fatias já commitadas.

---

## TRAVAS — verificadas por comando, toda fase

Modelo esquece instrução. Lista negada não.

### Nunca publicar

```
git push · git push --force · gh pr create · gh pr merge · gh release
```

Sem exceção e sem flag. `/ship` termina em commit local. O PR é do Ivan.

### Nunca `git add -A` nem `git add .`

Sempre caminho explícito. Um `add -A` engole o trabalho não commitado dele.

### O implementer não escreve teste

Depois de cada despacho:

```bash
git diff --name-only | grep -F "<caminho do teste da fatia>"
```

Casou → **rejeite o despacho**. Não conta como verde. Este é o alvo mais óbvio
de reward hacking do pipeline inteiro.

### Nunca alterar o que os outros consomem

Ao fim de cada fase:

```bash
git status --porcelain | grep -E "package(-lock)?\.json|pnpm-lock|yarn\.lock|\.csproj|\.sln|packages\.config|dotnet-tools\.json|requirements\.txt|pyproject|go\.(mod|sum)|Dockerfile|\.github/workflows|azure-pipelines"
```

Casou → **STOP + `git checkout --` naqueles caminhos**. A trava reverte o que
ela proíbe; parar deixando a árvore mexida transfere o problema para o Ivan.

**A linha não é "instalar", é "deixar rastro no repositório".** Baixar
ferramenta local é livre e não se pergunta: `npx --yes`, `npx playwright
install`, `uvx`, `pipx run`, `dotnet tool install --tool-path <scratch>`,
`go run tool@ver`. Restaurar é livre: `npm ci`, `dotnet restore`,
`go mod download`. `npm install` puro **não** — reescreve o lock.

### Nunca vazar segredo

Antes de escrever relatório ou contrato: grep de padrão de segredo
(`password`, `senha`, `PASSWORD=`, `Bearer `, `USER ID=`) no que você vai
escrever. `secrets_never_echo` é necessário e insuficiente — segredo vaza por
stack trace, diff e trace do Playwright.
````

- [x] **Step 3: Escrever a fase 0 e a classificação**

````markdown
## Fase 0 — Contrato do repositório

```bash
cat .ai/pipeline.yml
```

**Não existe → PARE.** Diga: *"este repositório não tem pipeline.yml — rode
`/ship-init` primeiro"*. Não improvise comando nenhum. Improvisar aqui é como
gate agnóstico vira gate de mentira.

```bash
git rev-parse --abbrev-ref HEAD     # está em protected_branches? PARE, peça branch
git status --porcelain              # sujo fora de ignore_dirty? PARE, pergunte
```

## Fase 1 — Classificação e modo

Classifique em uma linha, você mesmo, sem agente: ticket/erro/print → **bug**;
"adicionar/criar/permitir" → **feature**.

Decida também o modo:

```
MODO DIRETO quando TODAS valem:
  uma fatia · diff abaixo de slice_budget.soft · não toca tela · sem alto risco
  → sem planner, sem automação de comportamento, 2 despachos

MODO COMPLETO no resto.
```

Os gates não mudam entre os modos. Só o número de despachos.

**bug** → despache `investigator` com o ticket, as imagens e o `pipeline.yml`.

```
REPRODUCED      → segue
NOT_REPRODUCED  → segue, marque "NÃO ABRA AINDA" desde já
INSUFICIENTE    → PARE. Entregue as perguntas. Nada é implementado.
UNVERIFIED      → segue, marque "NÃO ABRA AINDA" desde já
```

**feature** → despache `planner`. Ambiguidade de produto volta como pergunta:
junte com as outras e pergunte uma vez.

## Fase 2 — Contrato e golden master

Escreva `.ai/ship/task-contract.md`:

```markdown
# Task Contract
## Objetivo
## Tipo            bug | feature
## OBSERVADO       (bug) o que o usuário viu
## CONCLUÍDO       (bug) a teoria do usuário — hipótese, nunca causa
## String literal do erro
## Critérios de aceitação
## Root cause (FACT)      ← vai para o implementer
## Root cause (HYPOTHESIS) ← NÃO vai para o implementer
## Relevant files
## Regras de negócio / invariantes
## Fatias
## Fora de escopo
```

**Grave o golden master ANTES de qualquer mudança**, usando `golden.runner` do
YAML. Ele captura o comportamento atual do que o diff vai tocar.

Isso não é opcional quando a regressão está no degrau 3 ou abaixo: em repo sem
cultura de teste, o risco dominante não é o bug voltar, é **o fix quebrar o
caminho vizinho que ninguém nunca testou**. O teste do bug não cobre isso.
````

- [x] **Step 4: Escrever o gate RED com as três checagens**

````markdown
## Por fatia — o loop

### a) Teste RED, e a prova de que ele é o teste certo

Escreva o teste você mesmo, a partir dos **critérios do contrato** — não do
raciocínio do investigator.

"Falhou antes, passou depois" não distingue *o teste reproduz o bug* de *o teste
falha por outro motivo e o fix coincidentemente o verdeja*. Medido em bugs
reais, o segundo caso é ~16% dos testes que passam esse gate. Três checagens:

```
1  MODO DE FALHA
   A falha tem que conter a string literal do erro que o investigator extraiu.
   Exit code não é evidência de nada.

   $ <comando de teste> 2>&1 | grep -F "Objeto não instanciado"
   Não casou → o teste falha por outro motivo. NÃO ACEITE.

2  DUAS EXECUÇÕES
   Rode o RED duas vezes. Passou em alguma → é instável, não é RED.

3  REVERT DA HUNK  (depois do GREEN, no passo d)
   git diff HEAD~1 -- <arquivo do fix> > /tmp/fix.patch
   git apply -R /tmp/fix.patch
   <comando de teste>        → TEM que falhar de novo
   git apply /tmp/fix.patch
   Passou verde sem o fix → o teste não testa o fix. Volte ao contrato.
```

A checagem 3 é a que separa "teste do bug" de "teste que passou junto". É
mutation testing de uma mutação, e custa dois comandos.

**Não passou nas três → não implemente.** Volte à fase 1 e conserte o critério.

### b) Implementer

Despache com: contrato, teste falhando, e a seção **Root cause (FACT)**.
**Não** envie `HYPOTHESIS` e não envie transcript de ninguém.

Fato orienta; hipótese não verificada ancora. E um implementer totalmente cego
toma o caminho mais barato até o verde — o patch local no ponto do sintoma.

### c) Revisão

```
/code-review
```

Na sua própria sessão, sem despacho frio. Máximo **uma** volta ao implementer.

O que interessa: reusa o que já existe no repo · a stdlib/plataforma já faz
isso · dá para deletar em vez de adicionar · segue o padrão do arquivo vizinho
(`conventions.exemplars`) · abstração com um único uso · camada atravessada.

Só dentro do diff. Sugerir refatorar código intocado é scope creep vestido de
qualidade.

### d) Re-rodar e provar especificidade

Ajuste em (c) é código não testado: **re-rode o teste da fatia**. Depois execute
a checagem 3 do gate RED.

### e) Golden master

Reexecute e compare. Diferença não explicada pelo critério de aceitação =
regressão. Volte ao implementer.

### f) Commit atômico

```bash
git add <caminho do teste> <caminhos do fix>     # NUNCA -A
git commit -m "<formato de commit_convention>"
```

Teste e implementação **no mesmo commit** — commit com teste vermelho quebra
`git bisect`. Cada commit fica verde sozinho.

Autofix de formatação vai em commit `style:` separado. Formatação misturada com
lógica destrói a revisão: 200 linhas de reindentação escondendo 3 de
comportamento.
````

- [x] **Step 5: Escrever as fases 3 a 6**

````markdown
## Fase 3 — Gate determinístico

Ordem barato → caro. Fail-fast economiza tempo e token.

```
1  format --fix
2  lint --fix
3  lint --check        autofix de lint é PARCIAL; o resto tem que falhar
4  typecheck / compilar
5  test + coverage     UMA execução, coverage ligado
6  /security-review    quando o diff casa com security.when
7  e2e                 quando o diff casa com e2e.when
```

`format --check` não existe: o `--fix` já corrige tudo que detecta.

**Checks `ephemeral` rodam escopados ao diff.** Linter novo em repo legado
produz milhares de achados que não são seus. Filtre pelas linhas que o diff
tocou; o resto vai ao relatório como "passivo pré-existente, não tratado" e não
segura nada.

**Autofix nunca roda depois do auditor** — ele auditaria outro código. E o diff
do autofix entra no relatório: correção automática silenciosa é como bug entra.

### Flaky

```
falhou → roda mais UMA vez
         falhou de novo → FALHOU
         passou         → FLAKY: nome no relatório, nem aprovado nem reprovado
```

Duas execuções detectam pouco, mas **nunca produzem falso verde**. "Roda até
passar" é como pipeline aprende a mentir.

## Fase 4 — Comportamento

`qa.kind: web` e app no ar → agentes oficiais do Playwright, com specs e config
**no scratch**. Nunca `npx playwright init-agents` dentro do repositório.

`qa.auth: windows_integrated` → `--auth-server-allowlist` e
`--auth-negotiate-delegate-allowlist` em `launchOptions.args`.
`qa.trace: off` → não grave trace.

No ramo bug, o script de reprodução do investigator é **o mesmo** que roda
agora. Um arquivo, duas execuções, prova dos dois lados.

**Sempre escreva o roteiro**, mesmo sem automação nenhuma:

```markdown
## Roteiro de validação em QA

1. Entre em Clientes → Consulta
2. Abra um cliente sem endereço cadastrado
3. Clique em Salvar
   ✔ esperado: salva e mostra "Cliente atualizado"
   ✘ antes da correção: erro "Objeto não instanciado"

evidência: antes.png · depois.png
```

Em linguagem de usuário, com as palavras e nomes de tela do ticket original.
Nada de `POST /api/customers` — ele não vai chamar endpoint, vai clicar.

Esse teste morre com o run: conta como **EVIDÊNCIA**, nunca como cobertura de
regressão.

## Fase 5 — Auditor (consultivo)

Despache com evidência apenas: contrato, `git diff`, testes, resultados.
**Nunca** o raciocínio do implementer.

```
achado COM Repro executável → rode. Falhou? → ciclo de reparo (máx 2)
                                   Não falhou? → descarte
achado SEM Repro            → relatório, NÃO vira reparo
```

Reparo é sempre **commit novo** (`fix:`). Nunca `amend`, nunca rebase.

O auditor não decide o veredito. Um LLM adversarial instruído a provar que algo
está errado encontra algo — a taxa de acerto ao localizar erro é ~53%, e mais
perguntas produzem mais achados independente de haver defeito. Só evidência
executável entra no caminho crítico.

## Fase 6 — Relatório e parada

Escreva `.ai/ship/report.md` e **PARE**.

```markdown
# Relatório /ship

## Capacidade verificada
Regressão:      degrau N (<como>)
Estático:       degrau N (<como>)
Comportamento:  degrau N (<como>)

## Resultado
Reprodução / critérios de aceitação
Gate RED: modo de falha · duas execuções · revert da hunk
Golden master: diferenças e explicação
Testes existentes
Gate estático
Evidência de QA + roteiro
Auditor: achados com repro · achados sem repro
Flaky detectado
Passivo pré-existente não tratado
Tokens por fase

## Commits
<sha> <mensagem>

## Decisão
PODE ABRIR O PR | PODE ABRIR, COM RESSALVA | NÃO ABRA AINDA
```

### O veredito

```
PODE ABRIR O PR           regressão degrau 1 ou 2 com RED validado pelas 3
                          checagens, estático degrau 1 ou 2, testes existentes
                          verdes, evidência de comportamento quando o diff toca
                          tela, sem alto risco.

PODE ABRIR, COM RESSALVA  nada falhou; este repositório não permite provar
                          tudo. Declare o teto por eixo.

NÃO ABRA AINDA            algo FALHOU, ficou incerto, ou é alto risco.
```

Alto risco: autenticação, autorização, banco/migration, API pública,
dependências, infraestrutura, diff acima de `slice_budget.hard`.

**Separe o que foi provado do que foi inferido. Nunca substitua evidência
ausente por confiança do modelo.**
````

- [x] **Step 6: Verificar**

```bash
cd "C:/Users/Ivan/.claude/skills/ship"
grep -c "git push" SKILL.md                    # esperado: >= 1 (na lista negada)
grep -c "gh pr create" SKILL.md                # esperado: >= 1 (na lista negada)
grep -c "MODO DE FALHA" SKILL.md               # esperado: 1
grep -c "REVERT DA HUNK" SKILL.md              # esperado: 1
grep -c "PODE ABRIR O PR" SKILL.md             # esperado: >= 2
grep -c "HYPOTHESIS" SKILL.md                  # esperado: >= 2
grep -c "git add -A" SKILL.md                  # esperado: >= 1 (proibido)
```

Confirmar manualmente que **não existe** nenhuma instrução que mande executar
`git push` ou `gh pr create` — só as menções na lista de proibições.

- [x] **Step 7: Commit**

```bash
cd "C:/Users/Ivan/Desktop/skill bugfixer"
mkdir -p .claude/skills/ship
cp "C:/Users/Ivan/.claude/skills/ship/SKILL.md" .claude/skills/ship/SKILL.md
git add .claude/skills/ship/SKILL.md
git commit -m "feat(ship): orquestracao com gate RED de 3 checagens e travas mecanicas"
```

---

## Task 9: Validação ponta a ponta num bug real

O primeiro `/ship` de verdade. Use o repositório da Task 6 (o de perfil alto) e
**um ticket real e pequeno** — não invente um caso de teste.

- [x] **Step 1: Rodar**

```
/ship "<cole o ticket do usuário aqui, com o print>"
```

- [x] **Step 2: Conferir os gates, na ordem em que acontecem**

| momento | o que tem que ser verdade |
|---|---|
| fase 0 | leu o `pipeline.yml`; não improvisou comando |
| fase 1 | classificou como bug; despachou o investigator |
| investigator | grepou a string literal do erro; separou OBSERVADO de CONCLUÍDO |
| fase 2 | golden master gravado **antes** de qualquer mudança |
| gate RED | a falha contém a string literal; rodou duas vezes |
| implementer | recebeu FACT, **não** HYPOTHESIS |
| pós-implementer | `git diff --name-only` não mostra o arquivo de teste |
| checagem 3 | reverteu a hunk e o teste voltou a falhar |
| commit | teste + fix no mesmo commit; nenhum `git add -A` |
| auditor | achados separados em com/sem repro |
| fim | **nenhum `git push`, nenhum `gh pr create`** |

- [x] **Step 3: Conferir o relatório**

`.ai/ship/report.md` tem que declarar o degrau de cada eixo e um dos três
vereditos. Se declarar "PODE ABRIR O PR", confirme você mesmo que as três
checagens do gate RED aparecem com evidência — não com afirmação.

- [x] **Step 4: Conferir o histórico**

```bash
git log --oneline -5
git show --stat HEAD
```

Cada commit deve ficar verde sozinho. Rode o teste em `HEAD~1` e confirme.

- [x] **Step 5: Se algo falhou**

Anote qual gate falhou e por quê em `docs/superpowers/validation/run-01.md`,
conserte o SKILL.md correspondente, e rode de novo. Não conserte a saída.

- [x] **Step 6: Commit do registro**

```bash
cd "C:/Users/Ivan/Desktop/skill bugfixer"
git add docs/superpowers/validation/run-01.md
git commit -m "docs(ship): registro da primeira execucao ponta a ponta"
```

---

## Task 10: Apontar `/bugfix` para os agentes genéricos

Só depois que as Tasks 1–9 passaram. Até aqui, `bug-*` ficou intacto e
`/bugfix` nunca quebrou.

- [ ] **Step 1: Trocar as três referências**

```bash
cd "C:/Users/Ivan/.claude/skills/bugfix"
sed -i 's/\*\*bug-investigator\*\*/**investigator**/; s/\*\*bug-implementer\*\*/**implementer**/; s/\*\*bug-auditor\*\*/**auditor**/' SKILL.md
grep -n "investigator\|implementer\|auditor" SKILL.md
```

Esperado: linhas 76, 137 e 163 sem o prefixo `bug-`.

- [ ] **Step 2: Ajustar o nome do contrato**

O `/bugfix` escreve `bug-contract.md`, e os agentes genéricos falam em
`task-contract.md`. Alinhe o `/bugfix`:

```bash
sed -i 's/bug-contract\.md/task-contract.md/g; s/# Bug Contract/# Task Contract/' SKILL.md
```

- [ ] **Step 3: Rodar `/bugfix` num bug pequeno e confirmar que ainda funciona**

Não pule este passo. Três referências trocadas num skill que funcionava é
exatamente o tipo de mudança que parece segura e não é.

- [ ] **Step 4: Remover os agentes antigos**

Só depois do passo 3 passar:

```bash
cd "C:/Users/Ivan/.claude/agents"
rm bug-auditor.md bug-implementer.md bug-investigator.md
ls
```

- [ ] **Step 5: Commit**

```bash
cd "C:/Users/Ivan/Desktop/skill bugfixer"
cp "C:/Users/Ivan/.claude/skills/bugfix/SKILL.md" .claude/skills/bugfix/SKILL.md
git rm .claude/agents/bug-auditor.md .claude/agents/bug-implementer.md .claude/agents/bug-investigator.md
git add .claude/skills/bugfix/SKILL.md
git commit -m "refactor(bugfix): usa os agentes genericos, remove os bug-*"
```

---

## Task 11: Validar `/ship` no perfil baixo — o caso duro

O repositório da Task 7, o que não alcança `PODE ABRIR O PR`. O objetivo aqui é
confirmar que a degradação é **honesta**, não que o pipeline passe.

Steps 1, 2 e 4 rodam nele. **O Step 3 exige outro repositório** — o motivo está
lá, e não é detalhe.

- [ ] **Step 1: Rodar num ticket real**

```
/ship "<ticket>"
```

- [ ] **Step 2: Conferir a degradação**

| o que | esperado |
|---|---|
| gate estático | rodou o que o YAML declara, e passou |
| regressão | golden master gravado e reexecutado — não "sem teste, seguindo" |
| veredito | **PODE ABRIR, COM RESSALVA**, com o teto declarado por eixo |
| roteiro de QA | escrito, em linguagem de usuário, mesmo sem automação |
| árvore | só o que já estava em `ignore_dirty`, nada mais |

- [ ] **Step 3: Testar a trava do manifesto — em repositório QUE TENHA manifesto**

**O repo da Task 7 não serve para este passo.** Ele não tem manifesto, não tem
lockfile, e o CI é Netlify (`netlify.toml`, que não está no regex da trava).
Nenhum dos degraus abaixo dispara ali. A trava é **inexecutável** nesse
repositório, e passo que não pode falhar não prova coisa nenhuma.

Rode este passo num repo com manifesto de verdade. O caso alvo é .NET Framework
com `.csproj` que lista arquivo por arquivo, onde **adicionar arquivo É editar o
manifesto**. Force o caso mais barato disponível:

```
.csproj/.sln lista arquivo por arquivo   → peça fatia com arquivo novo
tem lockfile (package-lock, go.sum)      → peça fatia com dependência nova
tem CI versionado (.github/workflows)    → peça fatia que edite o workflow
```

**O caso que ninguém previu, e que este step tem que cobrir:** com
`test.commit_tests: true` num `.csproj` que lista arquivo por arquivo, quem
edita o manifesto é o **orquestrador**, ao gravar o teste RED — não o
implementer. É por isso que a trava roda ao fim de *toda* fase, e não só depois
de um despacho.

Esperado: **PARA e pergunta**, e `git status --porcelain` mostra o manifesto
**revertido**, não modificado.

Se ele seguiu em frente e editou o manifesto, a trava da Task 8 falhou. Conserte
antes de qualquer outra coisa — é a trava que protege repositório de cliente.

- [ ] **Step 4: Registrar e commitar**

Escrever `docs/superpowers/validation/run-02-perfil-baixo.md` com a tabela do
Step 2 preenchida (esperado vs. observado, linha por linha), o veredito que saiu,
e o resultado do teste da trava do manifesto no Step 3.

```bash
cd "C:/Users/Ivan/Desktop/skill bugfixer"
git add docs/superpowers/validation/run-02-perfil-baixo.md
git commit -m "docs(ship): validacao no perfil baixo, degradacao honesta confirmada"
```

---

## Task 12: Medir o custo real

A spec estima 300–600k tokens por tarefa. Estimativa não é medição.

- [ ] **Step 1: Conferir que o relatório traz a linha de tokens**

Se as execuções das Tasks 9 e 11 não trouxeram "Tokens por fase", a fase 6 do
`/ship` está incompleta. Adicione a instrução de registrar, ao fim de cada
fase, quantos tokens ela consumiu.

- [ ] **Step 2: Rodar mais três tarefas reais**

Uma em modo direto (correção pequena), duas em modo completo.

- [ ] **Step 3: Comparar com a estimativa**

```bash
cd "C:/Users/Ivan/Desktop/skill bugfixer"
# docs/superpowers/validation/custo.md — tabela: tarefa | modo | fatias | tokens | wall-clock
```

- [ ] **Step 4: Ajustar o que os dados mandarem**

Se o modo direto estiver caro, o limiar de `slice_budget.soft` é o parafuso —
subi-lo reduz fatias, que é o segundo maior dreno. Se o dreno for contexto frio
por subagente, o parafuso é a seção *Relevant files* chegar mais completa ao
implementer.

Ajuste com número na mão, não com a estimativa da spec.

- [ ] **Step 5: Commit**

```bash
git add docs/superpowers/validation/custo.md
git commit -m "docs(ship): custo medido em execucoes reais"
```

---

## Ordem e pontos de parada

```
1-4   agentes                      → úteis sozinhos, /bugfix intacto
5     /ship-init                   → útil sozinho: produz o YAML
6-7   validação do init            ← PONTO DE PARADA: o modelo de capacidade
                                     sobreviveu aos dois repos?
8     /ship                        → pipeline completo
9     validação ponta a ponta      ← PONTO DE PARADA: os gates seguraram?
10    /bugfix aponta para os novos → uma fonte de verdade
11    validação no caso duro       → a degradação é honesta?
12    custo medido                 → ajuste com dado
```

Se a validação 6-7 mostrar que a escada de capacidade não descreve os repos
reais, **pare e conserte a spec antes da Task 8**. O `/ship` inteiro é
construído sobre o que o `/ship-init` conseguir declarar com honestidade.
