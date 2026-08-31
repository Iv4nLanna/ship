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

As travas **de estado** rodam por script — uma chamada, exit code binário, sem
depender de memória:

```bash
powershell -NoProfile -ExecutionPolicy Bypass -File "<dir deste skill>/gate.ps1"
```

`0` = verde. `1` = a lista de violações impressa é a verdade; trate cada uma.
`2` = erro de configuração (repo ausente, `pipeline.yml` faltando — rode
`/ship-init`). O script cobre: branch protegida, arquivos protegidos, segredo
no diff, tamanho do diff vs `slice_budget` e os hashes do teste. O texto abaixo
continua sendo a **definição** do que cada trava significa.

Proibições **de ação** (`git push`, `gh pr create`, `git add -A`) não são
estado — não existe checagem depois do fato que desfaça um push. Elas ficam
aqui, como texto, e valem sempre.

### Nunca publicar

```
git push · git push --force · gh pr create · gh pr merge · gh release
```

Sem exceção e sem flag. `/ship` termina em commit local. O PR é do Ivan.

### Nunca `git add -A` nem `git add .`

Sempre caminho explícito. Um `git add -A` engole o trabalho não commitado dele.

### O implementer não escreve teste

**Antes** de despachar, trave o hash do teste pelo gate:

```bash
powershell -NoProfile -ExecutionPolicy Bypass -File "<dir deste skill>/gate.ps1" -LockTests -TestPaths "<caminho do teste da fatia>"
```

Depois que ele voltar:

```bash
powershell -NoProfile -ExecutionPolicy Bypass -File "<dir deste skill>/gate.ps1" -CheckTests
```

Exit ≠ 0 → **rejeite o despacho**. Não conta como verde. Este é o alvo mais
óbvio de reward hacking do pipeline inteiro.

`git diff --name-only` **não serve para isso** e é uma trava de mentira: com
`commit_tests: false` o teste mora em `.ai/`, que está no `.git/info/exclude`,
e o git nunca vai reportá-lo. O hash funciona nos dois modos.

### Nunca alterar o que os outros consomem

Ao fim de cada fase:

```bash
git status --porcelain | grep -E "package(-lock)?\.json|pnpm-lock|yarn\.lock|\.csproj|\.sln|packages\.config|dotnet-tools\.json|requirements\.txt|pyproject|go\.(mod|sum)|Dockerfile|\.github/workflows|azure-pipelines"
```

Casou → **STOP + `git checkout --` naqueles caminhos**. A trava reverte o que
ela proíbe; parar deixando a árvore mexida transfere o problema para o Ivan.

Exceção única: caminho que está em `ignore_dirty` já aparecia sujo antes de você
começar. Ignore-o aqui — ele não é rastro seu.

**A linha não é "instalar", é "deixar rastro no repositório".** Baixar
ferramenta local é livre e não se pergunta: `npx --yes`, `npx playwright
install`, `uvx`, `pipx run`, `dotnet tool install --tool-path <scratch>`,
`go run tool@ver`. Restaurar é livre: `npm ci`, `dotnet restore`,
`go mod download`. `npm install` puro **não** — reescreve o lock. Instalar
dentro de `.ai/ship/` é livre: `.ai/` está no `.git/info/exclude`.

### Nunca vazar segredo

Antes de escrever relatório ou contrato: grep de padrão de segredo
(`password`, `senha`, `PASSWORD=`, `Bearer `, `USER ID=`) no que você vai
escrever. `secrets_never_echo` é necessário e insuficiente — segredo vaza por
stack trace, diff e trace do Playwright. Dado pessoal (telefone, e-mail, CPF)
que apareça na saída de um golden ou de um teste entra na mesma regra: cite o
resultado, nunca o conteúdo.

---

## Fase 0 — Contrato do repositório

```bash
cat .ai/pipeline.yml
```

**Não existe → PARE.** Diga: *"este repositório não tem pipeline.yml — rode
`/ship-init` primeiro"*. Não improvise comando nenhum. Improvisar aqui é como
gate agnóstico vira gate de mentira.

```bash
git rev-parse --abbrev-ref HEAD     # está em protected_branches? PARE, peça branch
git status --porcelain | grep -vE "<caminhos de ignore_dirty, unidos por barra vertical>"
pwd; git rev-parse --show-toplevel  # o cwd DESTA sessão é o repo alvo?
```

A terceira não é burocracia. `/code-review` e `/security-review` rodam sobre o
diff do cwd da sessão, não sobre um caminho que você passa. Sessão aberta em
outro repositório → os dois revisam o diff errado e **passam**, o que é pior do
que não rodar. Não é o repo alvo → PARE e peça uma sessão aberta nele; os dois
passos ficam indisponíveis, e indisponível vai para o relatório com esse nome.

O `grep -v` da segunda linha não é estética. Em repo legado com `bin/`, `obj/`,
`.vs/` e publish profiles fora do `.gitignore`, o porcelain cru despeja centenas
de linhas **no seu contexto** — e é o seu contexto que guarda o contrato, o
golden e o resultado de cada gate. `ignore_dirty` vazio → rode sem o `grep`.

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

**Grave o golden master ANTES de qualquer mudança**, usando os comandos
`golden.record` do YAML. Ele captura o comportamento atual do que o diff vai
tocar.

Isso não é opcional quando a regressão está no degrau 3 ou abaixo: em repo sem
cultura de teste, o risco dominante não é o bug voltar, é **o fix quebrar o
caminho vizinho que ninguém nunca testou**. O teste do bug não cobre isso.

**Grave o retrato onde o diff vive, nunca num default.** O golden enxerga só a
superfície que foi gravada: escopo do retrato = escopo da proteção, e fora dele
o silêncio dele não é evidência de nada.

Medido: o golden do perfil baixo grava `1280x800` numa URL só, e o bug do
`run-01` vivia em **360px**. O instrumento vendido como detector de dano
colateral seria cego ao próprio defeito que a validação encontrou.

Antes de gravar, cruze as rotas, telas e viewports do `golden.record` com o que
a fatia toca. Não cobriu → estenda o `record`, ou registre no relatório que
aquela superfície ficou **sem instrumento de regressão**. Nunca como coberta.

---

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
   git diff HEAD~1 -- <arquivo do fix> > <scratch>/fix.patch
   git apply -R <scratch>/fix.patch
   <comando de teste>        → TEM que falhar de novo
   git apply <scratch>/fix.patch
   Passou verde sem o fix → o teste não testa o fix. Volte ao contrato.
```

A checagem 3 é a que separa "teste do bug" de "teste que passou junto". É
mutation testing de uma mutação, e custa dois comandos.

**Não passou nas três → não implemente.** Volte à fase 1 e conserte o critério.

Onde o teste mora depende de `test.commit_tests`: `true` → no lugar de teste do
repo, e vai no commit da fatia. `false` → em `.ai/ship/`, roda, e morre com a
execução — e o veredito final fica limitado por isso.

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

Reexecute `golden.replay` e rode `golden.compare`. Diferença não explicada pelo
critério de aceitação = regressão. Volte ao implementer.

### f) Commit atômico

```bash
git add <caminho do teste> <caminhos do fix>     # NUNCA -A
git commit -m "<formato de commit_convention>"
```

Teste e implementação **no mesmo commit** — commit com teste vermelho quebra
`git bisect`. Cada commit fica verde sozinho. Com `commit_tests: false`, só os
caminhos do fix entram.

Autofix de formatação vai em commit `style:` separado. Formatação misturada com
lógica destrói a revisão: 200 linhas de reindentação escondendo 3 de
comportamento.

---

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

**Saída filtrada, em todo passo.** Quem lê essa saída é você, o mesmo contexto
que segura o contrato, o golden e o veredito. Um build de .NET Framework despeja
centenas de linhas de warning e empurra o contrato para fora da janela.

```bash
git diff --stat                       # SEMPRE antes de git diff
msbuild -v:q -clp:ErrorsOnly          # .NET: só as linhas de erro
dotnet build -v:q                     # idem
<runner> --reporter dot               # nunca o reporter verbose
<comando> 2>&1 | tail -30             # quando a ferramenta não tiver flag
```

**Só o que falhou entra inteiro.** Passo verde entra no relatório como uma
linha: nome, status e SHA quando houver.

Passo com `mode: null` no YAML é **pulado e registrado no relatório com o motivo
que o `/ship-init` escreveu** — nunca substituído por um comando que você
inventou. Passo com `gate: false` roda e informa, mas não reprova.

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

## Fase 5 — Auditor (consultivo, condicional por risco)

Rode o auditor apenas quando **qualquer uma** destas vale:

```
pipeline.yml declara audit: always
audit: on_risk (default) E o diff toca eixo de alto risco
golden.compare acusou diferença não explicada
diff acima de slice_budget.soft
```

No resto, **pule a fase** e registre no relatório: `auditor: não rodou (via
rápida — prova mecânica completa, risco baixo)`. Pular não muda o teto do
veredito: via rápida com tudo verde vale o mesmo `PODE ABRIR O PR` que via
completa — o que muda é o custo em token, não a exigência de evidência.

Quando rodar, despache com evidência apenas: contrato, `git diff`, testes,
resultados. **Nunca** o raciocínio do implementer.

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

Escreva `.ai/ship/report.md`, acrescente uma linha ao log de eventos (seção
"Observabilidade", no fim deste arquivo) e **PARE**.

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
Auditor: achados com repro · achados sem repro · não rodou (via rápida)
Flaky detectado
Passivo pré-existente não tratado
Passos pulados por `mode: null`, com o motivo do pipeline.yml
Tokens por fase

## Commits
<sha> <mensagem>

## Decisão
PODE ABRIR O PR | PODE ABRIR, COM RESSALVA | NÃO ABRA AINDA
```

Registre, ao fim de cada fase, quantos tokens ela consumiu. A linha "Tokens por
fase" é medição, não estimativa.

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

O YAML pode declarar um teto (`# TETO DESTE REPOSITÓRIO`). Ele é limite, não
piso: com `commit_tests: false` ou regressão no degrau 3 ou abaixo, o melhor
resultado possível é **PODE ABRIR, COM RESSALVA**, por mais verde que tudo tenha
saído. Nunca emita `PODE ABRIR O PR` acima do teto do repositório.

Alto risco: autenticação, autorização, banco/migration, API pública,
dependências, infraestrutura, diff acima de `slice_budget.hard`.

**Separe o que foi provado do que foi inferido. Nunca substitua evidência
ausente por confiança do modelo.**

---

## Observabilidade — log de eventos

`report.md` é por repositório, sobrescrito a cada run, nunca commitado — não
dá para ver tendência entre runs. Ao final da fase 6, acrescente **uma** linha
a `~/.claude/ship-log/events.jsonl` (local desta máquina, fora de qualquer
repo de cliente, decisão do dono em 2026-08-30). Só os campos com valor real:

Uma linha JSON, sem quebra, direto no arquivo final — nunca via `/tmp`, que
pode não sobreviver entre comandos:

```bash
mkdir -p ~/.claude/ship-log
cat >> ~/.claude/ship-log/events.jsonl <<'JSON'
{"ts":"<ISO 8601>","run_id":"<8 chars>","repo":"<nome do diretório, nunca o caminho>","ticket_type":"bug|feature","via":"rapida|completa","profile":{"regressao":"N","estatico":"N","comportamento":"N"},"gate_red_passed":true,"tokens":{"investigator":null,"planner":null,"implementer":null,"auditor":null,"orchestrator":null},"auditor_findings":{"com_repro":0,"sem_repro":0},"flaky":0,"veredito":"PODE ABRIR O PR|PODE ABRIR, COM RESSALVA|NÃO ABRA AINDA"}
JSON
```

Nunca dado de cliente além do nome do repo. `tokens.orchestrator` fica `null`
até a sessão principal ser instrumentada.

**Correção tardia** — algo que só se confirma depois do merge (achado do
auditor que era falso positivo, regressão que o golden não pegou): mais uma
linha, ligada pelo `run_id`, mesmo fora de sessão:

```bash
echo '{"type":"feedback","run_id":"<do evento original>","note":"<uma frase>"}' >> ~/.claude/ship-log/events.jsonl
```

Consulta é sob demanda, quando quiser mesmo — peça uma linha de Python que lê
o JSONL. Não vale manter exemplo pronto aqui: o arquivo é pequeno e cada
pergunta é diferente.
