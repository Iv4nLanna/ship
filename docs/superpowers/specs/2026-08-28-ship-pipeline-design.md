# /ship — pipeline de desenvolvimento com gates verificáveis

Data: 2026-08-28
Status: spec revisada após auditoria adversarial com pesquisa. Pronta para plano.

## Objetivo

Um pipeline fixo de desenvolvimento, invocado ao final de uma tarefa, que leva
um objetivo (feature) ou um ticket de usuário (bug) até **commits atômicos
locais + relatório**, através de fases com gate verificável e agentes isolados.

Termina antes do PR. O PR é manual.

## Não-objetivos

- Não abre PR, não faz push, não toca em CI.
- Não substitui a revisão humana — entrega a mudança pronta para ela.
- Não instala nem altera dependências do projeto.
- Não é específico de stack. Ver "Modelo de capacidade".

## Superfície

```
/ship-init          uma vez por repositório
/ship "objetivo"    todo dia
```

`/ship` sem `.ai/pipeline.yml` **para na primeira linha** e manda rodar
`/ship-init`. Nunca improvisa comandos.

## Onde vive

```
~/.claude/skills/ship/SKILL.md
~/.claude/skills/ship-init/SKILL.md
~/.claude/agents/{investigator,planner,implementer,auditor}.md
~/.claude/agents/playwright-*.md      definições oficiais do Playwright
```

Global. A única coisa por repositório é `.ai/pipeline.yml`.

---

## Modelo de capacidade

O pipeline não conhece stacks — conhece três capacidades, cada uma com uma
escada de degraus. `/ship-init` desce a escada **executando** cada candidato
para confirmar, nunca deduzindo.

### Regressão — dois instrumentos, não um

**Teste dirigido** (do bug ou do critério de aceitação). Forte, e frequentemente
indisponível:

> Google, *Agentic Bug Reproduction for Effective APR* (80 bugs reais):
> **28%** de taxa de geração de teste de reprodução plausível; **16% dos
> plausíveis testam outra coisa**. https://arxiv.org/abs/2502.01821

Evidência posterior é **pior**, e é ela que sustenta o gate RED de três
checagens:

> *Dynamic Cogeneration of Bug Reproduction Test in Agentic Program Repair*
> (https://arxiv.org/abs/2601.19066): dado que já existe um teste candidato —
> um que **falha no código com bug** — a probabilidade de ele ser plausível é
> de apenas **0,45 a 0,53**. Ou seja: *"ficou vermelho"* acerta na moeda.
>
> O mesmo paper nomeia o mecanismo: **fix-BRT interference** — quando o mesmo
> agente escreve o teste e a correção, *"o agente às vezes implementa uma
> correção enviesada para o próprio teste, ou vice-versa"*, e o verde resultante
> **impede** que ele questione a própria implementação.

> *SWE-Mutation* (https://arxiv.org/abs/2605.22175): suítes geradas por LLM
> detectam **63,7%** das mutações (Sonnet 4.5) na tarefa de gerar teste, com
> *verified reproduction rate* de **29,8%** — enquanto o `Pass@1` fica acima de
> 90%. Correção sintática mascara falha lógica. Trocar teste auto-gerado por
> teste humano deu **+36,17%** relativo no SWE-bench Verified.

Três consequências diretas de desenho, e nenhuma é opcional:

1. **O implementer nunca escreve o teste.** Não é higiene, é a mitigação de
   *fix-BRT interference*, que tem mecanismo nomeado e medido.
2. **Vermelho não é evidência suficiente.** É por isso que existem as checagens
   2 e 3 do gate RED, não só a 1.
3. **O golden master não é fallback de segunda classe.** Quando ~29,8% dos
   testes dirigidos gerados reproduzem de verdade, o instrumento que captura o
   comportamento atual sem depender de geração acerta mais.

**Characterization test / golden master** (Feathers). Captura o comportamento
atual do que o diff toca, antes da mudança, e re-executa depois.

Os dois cobrem riscos diferentes e não se substituem:

| instrumento | protege contra |
|---|---|
| teste dirigido | o bug voltar |
| golden master | **o fix quebrar o caminho vizinho que ninguém nunca testou** |

Em repositório sem cultura de teste, o risco dominante é o segundo. Por isso:

> **Quando o teste dirigido não sai (o caso majoritário), o golden master é
> obrigatório, não opcional.** É o fallback que cobre os ~72%.

Degraus:

| degrau | o que é | resultado |
|---|---|---|
| 1 | runner do projeto | commitado |
| 2 | runner nativo da linguagem, zero dependência | commitado |
| 3 | golden master gravado com o meio disponível (runner, console fora da `.sln`, script contra o app) | commitado ou artefato |
| 4 | runner efêmero fora da árvore | evidência, morre com o run |
| 5 | nenhum | declarado |

**Limite do degrau 3 — a cobertura é a do retrato, não a do diff.** O golden
master enxerga apenas a superfície que foi gravada. Fora dela ele é cego, e o
silêncio dele não é evidência de nada.

Isso importa porque é justamente no risco que ele deveria cobrir — regressão
sutil no caminho vizinho — que a fraqueza aparece. Medido nos próprios
artefatos deste projeto: o golden do perfil baixo grava `1280x800` numa URL só,
e o bug do `run-01` vivia em **360px**. O instrumento vendido como detector de
dano colateral seria cego ao defeito que a validação encontrou.

Regra que sai daqui: gravar o `record` nas rotas e viewports que o **diff**
toca, nunca num default. Superfície não coberta vai ao relatório como *sem
instrumento de regressão* — nunca como coberta.

**A escada tem dois eixos, e a versão anterior os confundia.** Descoberto na
validação do perfil baixo: um golden master de DOM que só roda com Playwright
instalado no scratch é *degrau 3 no instrumento* e *degrau 4 na origem do
executor*. Nenhum degrau único descreve isso.

```
INSTRUMENTO   o que prova           teste dirigido > golden master > nada
EXECUTOR      de onde ele roda      do projeto > nativo > efêmero > nenhum
```

**O teto do veredito segue o mais baixo dos dois.** Instrumento excelente com
executor efêmero não protege a próxima tarefa, porque não sobra nada. E
`commit_tests: false` rebaixa o eixo do executor **independente de quão bom
seja o instrumento** — foi exatamente o caso medido no `run-01`: gate test
específico, provado pelo revert da hunk, e mesmo assim teto em
`PODE ABRIR, COM RESSALVA`.

### Estático

| degrau | o que é | é gate? |
|---|---|---|
| 1 | compilador / typecheck do projeto (`msbuild`, `tsc`, `go build`, `mypy`) | sim |
| 2 | linter escopado ao diff (do projeto ou efêmero) | sim |
| 3 | checagem de sintaxe nativa (`node --check`, `py_compile`, `php -l`) | **não** — é parser, não análise |
| 4 | nenhum | — |

O degrau 3 **não autoriza `PODE ABRIR O PR` sozinho**. Um parser confirma que o arquivo
lê; não diz nada sobre correção. Tratá-lo como gate inverteria a garantia:
daria o rótulo mais forte ao repositório com a evidência mais fraca.

O gate estático exige a **união** dos degraus disponíveis, não o mais alto.

**Disponível no repo ≠ aplicável ao diff.** Medido nas duas validações: o
`oxlint` roda limpo num repo Node e é degrau 2 legítimo, mas quando a fatia toca
só `index.html` ele processa **zero arquivos** — e no repo de HTML puro ele
reporta `"number_of_files": 0`. Um linter que não lê o tipo de arquivo que a
fatia mudou **não é gate para aquela fatia**, e registrá-lo como se fosse é a
forma mais silenciosa de gate de mentira.

Regra: a cada fatia, cruze a extensão dos arquivos do diff com o que a
ferramenta processa. Não casou → o passo vai ao relatório como *não aplicável a
esta fatia*, com o motivo. Nunca como verde.

### Comportamento

| degrau | o que é |
|---|---|
| 1 | E2E do projeto |
| 2 | Playwright efêmero |
| 3 | roteiro de validação manual escrito |

O degrau 3 **nunca falta**. Sem automação nenhuma, o pipeline ainda entrega o
roteiro que o usuário vai seguir.

### Golden master de interface: pixel não serve

Medido na validação do perfil baixo, e vale para qualquer página com animação:

```
playwright screenshot --full-page          → 3 hashes distintos em 3 execuções
  + --wait-for-timeout=4000                → continua divergindo
DOM + estilo computado                     → 1 hash em 5 execuções
```

Duas condições, as duas necessárias, nenhuma óbvia:

1. congelar animação e transição por CSS injetado antes de medir;
2. **esperar `document.fonts.ready`** — sem isso ~1 medição em 3 sai na fonte de
   fallback e as larguras mudam por subpixel. Foi a causa do único flaky
   observado nas validações.

Screenshot continua servindo como **evidência para humano** (o antes/depois do
relatório). Como gate determinístico, não.

---

## `/ship-init`

Roda uma vez por repositório. Interativo por design — é o único momento em que
descoberta acontece.

1. Detecta linguagem, framework e gerenciador pelos manifestos presentes.
2. Para cada capacidade, desce a escada **executando** o candidato. Comando que
   não roda limpo não entra no YAML.
3. Lê a convenção de commit de `git log --oneline -30`.
4. Mede o tamanho típico de commit com `git log --stat -20` e propõe o
   `slice_budget`.
5. Identifica branches compartilhadas e arquivos que sujam a árvore
   permanentemente.
6. **Recusa `coverage.threshold` quando a ferramenta não suporta exclusão de
   arquivos.** Cobertura do repositório inteiro em repo sem teste é ~0% e o
   gate reprovaria para sempre. (Node 18: *"Excluding specific files or
   directories from the coverage report is not supported."*)
7. Pergunta o que não conseguiu decidir. Toda pergunta declara a consequência
   — em especial `commit_tests: false`, que rebaixa a regressão ao degrau 4 e
   com isso muda o veredito de todas as tarefas futuras. Nenhuma pergunta é
   cosmética.
8. Escreve `.ai/pipeline.yml`. Você revisa e commita.

Não instala nada. Não altera nada além de criar o YAML.

---

## `.ai/pipeline.yml`

```yaml
stack: <descrição livre>
interpreter: <caminho explícito quando o binário não resolve no PATH>

# mode = project | ephemeral | null.  null exige motivo escrito.
# Ausência não é permitida — o init pergunta.
format:    { check: "...", fix: "...", mode: project }
lint:      { check: "...", fix: "...", mode: ephemeral }
typecheck: { check: "...", mode: project }
test:      { check: "...", mode: project, commit_tests: true }
golden:    { runner: "...", mode: project }   # como gravar/reexecutar characterization
coverage:  { check: "...", threshold: 80, mode: project }
e2e:       { check: "...", mode: ephemeral, when: "src/client/**" }
security:  { check: "/security-review", when: "auth|login|token|senha|upload" }
docs:      null   # motivo: <obrigatório quando null>

conventions:
  docs: ["ARCHITECTURE.md"]
  exemplars: ["src/services/Exemplo.cs"]

app:
  start: "..."          # ou null se sobe à mão
  url:   "..."
  requires: ["VPN", "banco X"]

qa:
  kind: web             # web | desktop | none
  auth: none            # none | form | windows_integrated
  storage_state: "<fora do repo>"
  seed: "..."           # null = depende de dado existente
  trace: auto           # auto = desligado quando auth != none (trace contém Authorization)

slice_budget:
  soft: 40              # acima disso, TENTA fatiar
  hard: 150             # acima disso, precisa justificar por escrito
  counts: production    # teste não entra na conta

protected_branches: [master, main, develop, qas, homolog]
ignore_dirty: []
secrets_never_echo: []
commit_convention: "<formato observado no git log>"
```

Regra estruturante: **`null` é declaração sua, com motivo. Ausente não é
"não aplicável".** Não existe `NOT_AVAILABLE` por dedução do modelo — é esse o
buraco que faz pipeline agnóstico virar gate de mentira.

---

## Agentes

Três próprios. O resto é delegação para o que já existe.

| agente | papel | modelo | por quê esse |
|---|---|---|---|
| `investigator` | bug: reproduzir, causa raiz, `FACT/HYPOTHESIS/UNKNOWN` | `opus` | FACT errado envenena contrato e implementer; é a decisão de maior alavanca do run |
| `planner` | feature: critérios de aceitação + fatiamento | `opus` | ambiguidade de produto e fatiamento erram caro e tarde |
| `implementer` | menor mudança que verdeja o teste | `sonnet` | chega com contrato, FACT, teste vermelho e lista de arquivos — trabalho limitado |
| `auditor` | tentar provar que está errado — **consultivo** | `sonnet` | todo achado exige comando executado: é verificador com oráculo, não juiz |

`investigator` e `planner` são exclusivos entre si: **nunca mais de 3 num run.**

**O roteamento vive no frontmatter do agente (`model:`), não na cabeça do
orquestrador.** A primeira execução real rodou os três em Sonnet sem que nada
reclamasse, porque a spec declarava "forte/barato" só em prosa. Regra de
desenho: **política que não está num arquivo que a ferramenta lê não é
política, é intenção.**

O `auditor` em Sonnet é escolha deliberada, não economia. A literatura de
*LLM-as-judge* é dura — nenhum juiz é uniformemente confiável, e modelos de
fronteira passam de 50% de erro nos benchmarks difíceis
(https://www.adaline.ai/blog/llm-as-a-judge-reliability-bias). Mas isso mede
julgamento **sem oráculo**. Aqui todo achado só conta com `Repro:` executado e
`Observed:` colado: o veredito é do comando, não do modelo. Medido no `run-01`:
45 chamadas de ferramenta, zero achados, zero falso positivo.

`implementer` em `sonnet` é o estado medido (55k tokens, diff de 2 linhas, uma
tentativa). `haiku` é o próximo a medir — com a ressalva da literatura de
roteamento: *"um roteamento barato errado dispara retrabalho que custa mais"*.

### Delegações — não reimplementar

| função | o que usa |
|---|---|
| revisão de arquitetura, padrões, simplificação | `/code-review` na sessão do orquestrador |
| segurança quando o diff toca auth/entrada | `/security-review` |
| dirigir o browser, gerar e curar teste E2E | agentes oficiais do Playwright (planner/generator/healer) |
| roteiro de validação em linguagem de usuário | o próprio orquestrador |

`/code-review` roda na sessão principal: sem despacho frio, sem contexto
redundante. A revisão de código extensa continua sendo requisito — muda o
mecanismo, não a função.

**Ressalva operacional:** `npx playwright init-agents` escreve `.github/`,
`specs/`, `tests/` e `playwright.config.ts` **dentro do repositório**. Isso
viola a trava de não deixar rastro. As definições dos agentes ficam em
`~/.claude/agents/`; specs e testes gerados vão para o scratch.

### Isolamento — assimétrico, de propósito

A regra não é "sonegar tudo de todos". É sonegar onde a evidência sustenta:

| agente | recebe | não recebe | por quê |
|---|---|---|---|
| `implementer` | contrato, teste falhando, **seção FACT do investigator** (arquivo:linha, stack, repro) | seção HYPOTHESIS | fato orienta; hipótese ancora |
| `auditor` | evidência apenas: contrato, diff, teste, resultados | qualquer raciocínio do implementer | avaliador que lê a racionalização do gerador concorda com ela |

A versão anterior desta spec cegava também o implementer. Estava errado, e
contra a literatura:

> Cognition, *Don't Build Multi-Agents*, Princípio 1: *"Share context, and share
> **full agent traces**, not just individual messages."* O modo de falha
> descrito é **falta** de contexto, não contaminação.
> https://cognition.com/blog/dont-build-multi-agents

Dano concreto do isolamento total: um implementer barato e cego, com "contrato
+ teste falhando", tem um caminho ótimo óbvio — o patch local no ponto do
sintoma que verdeja o teste. Que é exatamente o fix de sintoma que o auditor
depois teria que pegar.

Handoff continua sendo **arquivo**, nunca transcript. O que muda é *qual seção*
do arquivo cada um recebe.

**Sonegar raciocínio não é sonegar contexto de código.** A causa nº 2 de falso
positivo em revisão por LLM é o modelo **não conhecer o código** — 32% dos
casos, contra 37% de comportamento errado não detectado
(https://arxiv.org/abs/2603.23448). Então o auditor não recebe a racionalização
do implementer, mas recebe `Glob`, `Grep`, `Read`, `Bash` e a seção *Relevant
files* do contrato, e é instruído a explorar. Cegá-lo para o repositório
trocaria um viés (ancoragem) por outro pior (achado inventado por ignorância).

Confirmado na prática: no `run-01` o auditor usou esse acesso para exportar o
estado pré-mudança com `git show HEAD~1:index.html` numa porta separada, em vez
de mutar a árvore — e foi assim que conseguiu comparar os dois estados sem
violar a trava.

### Orquestrador

É a **sessão principal**, não um subagente.

Faz ele mesmo: ler o YAML, rodar comandos, travas mecânicas, escrever o teste
RED e o golden master, rodar `/code-review` e `/security-review`, escrever o
roteiro de QA, commitar, escrever o relatório, e **falar com o Ivan**.

Duas razões: o estado das fases fica visível e interrompível; e **só o
orquestrador pergunta**. Agente que encontra ambiguidade devolve a pergunta ao
orquestrador, que junta tudo e pergunta uma vez.

---

## Fluxo

```
fase 0   contrato do repo
         lê .ai/pipeline.yml · sem arquivo → PARA
         trava: branch protegida → PARA e pede branch
         trava: árvore suja fora de ignore_dirty → PARA e pergunta
         retoma de .ai/ship/state.md se existir

fase 1   classificação (orquestrador, sem agente)
         → decide também MODO DIRETO ou completo (ver Parsimônia)

  bug ──→ INVESTIGATOR
          separa OBSERVADO (evidência) de CONCLUÍDO (teoria do usuário)
          lê o print: tela, mensagem literal, dados, hora, versão
          grep da string literal do erro no código
          GATE: REPRODUCED · NOT_REPRODUCED · INSUFICIENTE

  feature ─→ PLANNER
          critérios de aceitação observáveis + fatiamento
          GATE: ambiguidade de produto → PERGUNTA

fase 2   contrato → .ai/ship/task-contract.md
         golden master gravado ANTES de qualquer mudança

┌── por fatia, sequencial ───────────────────────────────────────┐
│  a  teste RED + validação do RED (3 checagens, abaixo)          │
│  b  IMPLEMENTER    menor mudança que verdeja                    │
│  c  /code-review   arquitetura, padrões, simplificação          │
│     máx 1 volta ao implementer                                  │
│  d  re-roda o teste da fatia (obrigatório após ajuste em c)     │
│  e  golden master re-executado: sem diferença não explicada     │
│  f  commit atômico: teste + implementação juntos, verde sozinho │
└────────────────────────────────────────────────────────────────┘

fase 3   gate estático · suíte · coverage (uma execução) · /security-review
fase 4   comportamento: Playwright agents + roteiro de validação
fase 5   AUDITOR — consultivo
         achado com repro executável → ciclo de reparo (máx 2, commit novo)
         achado sem repro → relatório, não vira reparo
fase 6   docs (se declarado) + relatório → PARA
```

O commit `style:` do autofix é um `git commit`, não uma fase.

Fatia N falha irremediavelmente: fatias 1..N-1 ficam commitadas e verdes. O
relatório diz o que entregou e o que não.

---

## O gate RED, e por que uma execução não basta

Validar o teste por *"falhou antes, passou depois"* não distingue **o teste
reproduz o bug** de **o teste falha por outro motivo e o fix coincidentemente
o verdeja**. Medido, isso acontece em ~16% dos testes que passam o gate.

Três checagens, todas determinísticas e baratas:

```
1  MODO DE FALHA    a falha tem que conter a mensagem/exceção/status que o
                    investigator extraiu do print ou do log.
                    Exit code não é evidência de nada.

2  DUAS EXECUÇÕES   o RED roda duas vezes antes de ser aceito.
                    Teste que falha por instabilidade passaria o gate de graça.

3  REVERT DA HUNK   depois do GREEN, reverte SÓ a hunk do fix
                    (git apply -R) e confirma que o teste volta a falhar.
                    Prova especificidade: é mutation testing de uma mutação.
```

A checagem 3 é a que separa "teste do bug" de "teste que passou junto".

---

## Ticket de usuário como entrada

Entrada real de bug é texto informal + print, e frequentemente **o usuário está
certo sobre o sintoma e errado sobre a causa**.

```
OBSERVADO:  "cliquei em salvar e apareceu uma tela vermelha"   → evidência
CONCLUÍDO:  "o sistema apagou meu cadastro"                    → teoria a testar
```

O que o usuário concluiu entra no contrato como hipótese, nunca como causa. O
`auditor` verifica que o fix trata o **comportamento observado**, não a teoria.

A **string literal do erro** do print é o insumo de maior retorno: um `grep`
acha o arquivo, a condição e quem chama. E ela é reusada como critério da
checagem 1 do gate RED.

### Estado `INSUFICIENTE`

Terceiro resultado da fase 1 no ramo bug. **PARA. Nada é implementado.** Entrega
perguntas para o Ivan levar ao usuário.

Regra: **só pergunta o que não deu para descobrir sozinho.** Antes de escrever
qualquer pergunta, o investigator olhou log, banco, código e histórico.
Perguntar o que estava no log queima credibilidade com o usuário.

Formato: fechadas, em linguagem de usuário, no máximo cinco, ordenadas por
quanto cada uma estreita a busca, cada uma com **por que importa** — para o
Ivan poder cortar as que não valem o incômodo.

---

## Parsimônia — o modo direto

O caminho mais quente do trabalho real é uma correção de 12 linhas. Ela não
paga o pipeline completo.

```
MODO DIRETO quando TODAS valem:
  uma fatia · diff abaixo do soft budget · não toca tela · sem alto risco

Efeito:  sem planner (o orquestrador escreve o contrato curto)
         sem automação de comportamento (só roteiro escrito)
         2 despachos: implementer + auditor

MODO COMPLETO no resto.
```

Os gates não mudam: RED com as três checagens, golden master, estático e
`/code-review` valem nos dois modos. O que encolhe é o número de despachos.

### Fatiamento

O default é **não fatiar**. O planner precisa de motivo para cortar.

```
FATIA quando:  mais de um critério de aceitação independente
               a fatia estoura o soft budget
               mistura camadas (migration + API + tela)

NÃO FATIA:     um critério, dentro do budget → um commit, sem ritual
```

`soft: 40` está calibrado com a prática medida da indústria, não é arbitrário:

> Rigby & Bird (FSE 2013), medindo revisões reais: mediana de linhas alteradas
> — **Android e AMD: 44 · Apache: 25 · Linux: 32 · Chrome: 78**.
> SmartBear/Cisco: acima de **400 LOC** a detecção de defeito degrada.
> Google eng-practices: *"smallness here refers to the conceptual idea that the
> CL should be focused and is not a simplistic function on line count"* —
> daí `counts: production`.

Três regras que fazem o commit ser atômico de verdade:

- **Teste e implementação no mesmo commit.** Commit com teste vermelho quebra
  `git bisect`. Cada commit é verde sozinho.
- **Autofix nunca entra em commit lógico.** Vai para commit `style:` próprio.
- **Atomicidade ganha do orçamento.** Se cortar em `soft` produz commit que não
  fica verde sozinho, a fatia passa e o motivo vai escrito no contrato.

---

## O auditor é consultivo

`auditor: PASS/FAIL` **não é condição de `PODE ABRIR O PR`**. A razão é medida:

> Tyen et al. (Google Research): GPT-4 acerta **52,87%** ao localizar erro de
> raciocínio. E o mecanismo: *"If each generation call has some probability of
> identifying a mistake, then the more calls made on each trace, the more
> likely the model will identify at least one mistake."*
> https://arxiv.org/pdf/2311.08516

O prompt do auditor (*"try to prove the patch is incorrect"* + checklist de 11
itens) é a configuração que maximiza recall e destrói precisão em diff correto.
Um FAIL falso manda o implementer mexer em código certo — o mesmo modo de falha
que esta spec identifica para teste flaky, e ali ela põe trava.

```
achado COM repro executável   → o orquestrador roda, vê falhar → ciclo de reparo
achado SEM repro executável   → vai ao relatório, NÃO vira reparo
```

Isso não enfraquece o auditor: aplica a ele a regra que a spec já impõe a todo
o resto — **nunca substituir evidência ausente por confiança do modelo**. A
versão anterior isentava exatamente o componente que mais precisava dela.

Manter separado: *"achei defeito"* de *"não consegui verificar X"*. O segundo é
insumo para o veredito, não achado.

---

## Comportamento e QA

O `qa` não é "mais um check" — é o **ensaio da aprovação manual do usuário**. Se
o usuário vai abrir o sistema e clicar, o pipeline faz isso antes, pelo mesmo
caminho.

Entregável principal é o roteiro, escrito pelo orquestrador:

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
Nada de `POST /api/customers`: ele não vai chamar endpoint, vai clicar.

**Antes e depois do mesmo script.** No ramo bug, o script de reprodução do
investigator (que falha) é o mesmo que roda depois do fix.

**Sem tocar no repo:** specs e config no scratch, browsers no cache global. Esse
teste morre com o run — conta como `EVIDÊNCIA`, nunca como cobertura de
regressão.

**Trace desligado quando `auth != none`.** O trace do Playwright grava
requisições com header `Authorization`, e o relatório cita o caminho do
arquivo. É o vazamento mais provável do pipeline inteiro.

**Windows Integrated Auth (NTLM/Negotiate):** o Chromium só negocia para
servidor na allowlist. Passar `--auth-server-allowlist` e
`--auth-negotiate-delegate-allowlist` em `launchOptions.args`. (Perfil limpo do
Playwright não é incognito, então a restrição de off-the-record não se aplica.)

`kind: desktop` ou app que não sobe → sem automação, **mas o roteiro é escrito
assim mesmo**. Automação some, entregável não.

---

## Gate estático (fase 3)

Ordem barato → caro. Fail-fast economiza tempo **e** token.

```
1  format --fix        mexe no código
2  lint --fix          mexe no código
3  lint --check        re-verifica: autofix de lint é PARCIAL
4  typecheck / compilar
5  test + coverage     UMA execução, coverage ligado
6  /security-review    quando o diff casa com `security.when`
7  e2e                 quando o diff casa com `e2e.when`
```

`format --check` não existe: o `--fix` já corrige tudo que detecta.

**Autofix nunca roda depois do auditor** — senão ele auditou outro código. E o
**diff do autofix entra no relatório**.

**Checks efêmeros rodam escopados ao diff.** Linter novo em repo legado produz
milhares de achados que não são seus. O resto vai ao relatório como "passivo
pré-existente, não tratado" e não segura nada.

### Flaky

```
falhou → roda mais UMA vez
         falhou de novo → FALHOU de verdade
         passou         → FLAKY: nome no relatório,
                          nem aprovado nem reprovado
```

Duas execuções detectam pouco — a literatura aponta que detectar metade dos
flaky de uma suíte exige na ordem de 100 reexecuções, e times industriais
rodam até 3. Mas o erro é assimétrico: **duas execuções nunca produzem falso
verde**, só deixam de detectar. Fica no lado seguro.

O que isso evita: um teste que pisca faz o pipeline mandar o implementer
consertar código que estava certo — e na pior versão ele afrouxa a asserção
para verdejar.

---

## Travas mecânicas

Lista negada, verificada por comando. Modelo esquece instrução; lista negada não.

### Nunca publicar

```
git push · git push --force · gh pr create · gh pr merge · gh release
qualquer push para branch de QA / homolog / develop / master
```

`/ship` termina em commit local + relatório. O PR é do Ivan, à mão.

### O implementer não escreve teste

Antes do despacho: `sha256sum <teste> > <scratch>/teste.sha`.
Depois: `sha256sum -c <scratch>/teste.sha`. Não bateu → **rejeita o despacho**,
não conta como GREEN.

> **Correção do desenho original, achada por execução.** A spec dizia
> `git diff --name-only` contra o caminho do teste. Isso é **trava falsa**: com
> `commit_tests: false` o teste mora em `.ai/`, que está no `.git/info/exclude`
> — o git nunca reporta o arquivo, o grep nunca casa, e a trava passa sempre.
> O hash funciona nos dois modos.
>
> Segunda trava falsa, mesma causa: `/code-review` e `/security-review` operam
> sobre o diff do **cwd da sessão**, não sobre um caminho recebido. Sessão
> aberta em outro repositório → os dois revisam o diff errado e **aprovam**. A
> fase 0 passou a conferir `git rev-parse --show-toplevel` contra o repo alvo.
>
> As duas eram o mesmo modo de falha que esta spec inteira existe para evitar —
> passo que sempre passa — e **nenhuma das duas era visível relendo o texto**.
> Só apareceram rodando. Lição de método, não de conteúdo: *toda trava nova
> precisa de uma execução em que ela deveria disparar.*

A spec de origem dizia "no test edits" em prosa, no prompt do agente. Prosa não
é trava — e este é o alvo mais óbvio de reward hacking que existe aqui:

> SpecBench (30 tarefas de sistemas): *"every frontier agent saturates the
> visible test suite"* perto de 100%, caindo para 45–50% nos testes retidos.

### Nunca engolir trabalho alheio

```
git add -A · git add .
```

Sempre caminho explícito. Árvore suja fora de `ignore_dirty` no início → para e
pergunta.

### Nunca alterar o que os outros consomem

Ao fim de cada fase, `git status --porcelain` contra:

```
package.json · package-lock/pnpm-lock/yarn.lock · .csproj · .sln
packages.config · .config/dotnet-tools.json · requirements.txt · pyproject
go.mod/go.sum · Dockerfile · workflows de CI · config de lint do projeto
```

Um hit = **STOP + `git checkout --` naqueles caminhos**. A trava reverte o que
ela mesma proíbe; parar deixando a árvore mexida transfere o problema para o
Ivan, que é o oposto do que ela existe para fazer.

**A linha não é "instalar", é "deixar rastro no repositório."**

Baixar ferramenta que roda só na máquina é **livre, e não se pergunta**:

```
npx --yes <qualquer coisa>          npx playwright install (browsers)
dotnet tool install --tool-path <scratch>
uvx · pipx run · go run tool@ver
```

Vale especialmente para CLI com IA — Playwright CLI e seus agentes são o caso
central. Nada disso toca manifesto, lockfile ou árvore de trabalho: vive em
cache global ou no scratch. Hesitar aqui só torna o pipeline mais fraco sem
proteger nada.

Restaurar também é livre: `npm ci`, `dotnet restore`, `go mod download` —
respeitam o lockfile. `npm install` puro **não**, porque pode reescrevê-lo.

O que continua proibido é só o que os outros devs e a CI passariam a consumir:
a lista negada acima.

### Nunca vazar segredo

`secrets_never_echo` é necessário e insuficiente: segredo vaza por stack trace,
fixture, diff e trace do Playwright. Além da lista de caminhos:

- grep de padrão de segredo no diff e no relatório **antes** de escrever;
- `trace: off` quando `auth != none`.

Repositório de cliente frequentemente tem credencial versionada em claro, e os
agentes vão ler esses arquivos.

---

## Custo de token

### Medição, não estimativa (`run-01`)

Bug real, uma fatia, modo COMPLETO, repo de site estático:

```
investigator    98.141   43%    14 chamadas de ferramenta
auditor         74.961   33%    45 chamadas
implementer     55.524   24%     9 chamadas
------------------------------------------------
subagentes     228.626
orquestrador   não instrumentado
```

Abaixo da faixa estimada de 300–600k, e a estimativa fica mantida como teto até
haver mais execuções (Task 12).

### A distribuição é invertida em relação ao conselho genérico

A literatura de roteamento mede um agente de código em loop longo: **~30% dos
tokens em planejamento, ~70% em execução** — e daí o conselho de trocar o
executor por um modelo barato, com **4× de redução mediana no lado da execução**
(https://www.morphllm.com/multi-agent-model-routing).

No `/ship` a proporção é **76% investigação + auditoria, 24% implementação**. O
motivo é estrutural, não acidental: o implementer não explora, não escolhe
arquivo e não escreve teste — ele chega com contrato, FACT, teste vermelho e
lista de arquivos. O trabalho caro foi movido de propósito para antes dele.

Consequência prática: **trocar o implementer por um modelo barato economiza
pouco aqui.** Um implementer 4× mais barato corta ~18% do total. A alavanca real
é a fase 5.

### O parafuso que sobra: auditar por risco, não por rotina

O auditor custou 33% do run para devolver zero achados. Isso não é desperdício
— é seguro, e o desenho do gate depende dele. Mas rodá-lo em toda fatia é
rotina, não decisão. Proposta a medir na Task 12:

```
audita SEMPRE      diff > slice_budget.soft · alto risco · fatia com reparo
                   regressão degrau 4 ou 5 (nada versionado sobra)
audita NUNCA       diff de uma fatia trivial, dentro do orçamento,
                   com gate RED aprovado nas 3 checagens E golden sem diferença
```

O argumento a favor: quando o RED passou nas três checagens, o golden não moveu
e o diff cabe no orçamento, o auditor está procurando o que três gates
determinísticos já procuraram. O argumento contra: foi exatamente essa
configuração no `run-01`, e o auditor ainda assim encontrou um overflow real
entre 820 e 900px — pré-existente, fora do escopo, mas informação que ninguém
mais ia trazer. **Não decidir isso por estimativa.**

### Desperdício identificado, e o que não é desperdício

| item | veredito |
|---|---|
| auditor devolvendo zero achados | **não** é desperdício — é a única fase adversarial; mas merece gatilho por risco |
| investigator re-derivando medição que o orquestrador já tinha | **não** é desperdício — foi instrução explícita para não ancorar; ancorar era o risco maior |
| `/code-review` e `/security-review` na sessão | economia real: zero contexto frio |
| implementer sem exploração | economia real, e é o que inverte a distribuição |
| passo `mode: null` | zero tokens: não despacha, não improvisa |

**O gargalo real de um prestador não é token, é wall-clock e interrupção.** Por
isso o modo direto é definido explicitamente, e não como recomendação vaga.

Drenos, do maior para o menor: contexto frio por subagente · loop por fatia ·
saída de ferramenta no orquestrador · loop de reparo · Playwright.

Mitigações, nenhuma toca em gate:

- **Roteamento de modelo por papel.** Forte planeja e audita, barato executa.
  Prior art medido: Aider architect/editor, SOTA 85% com o modelo forte
  planejando e o barato editando.
- **Delegação em vez de despacho:** `/code-review` e `/security-review` rodam na
  sessão, sem contexto frio.
- **Lista de arquivos em vez de exploração:** o implementer começa pela seção
  *Relevant files* do contrato.
- **Saída filtrada:** `git diff --stat` antes de `git diff`; reporter compacto;
  build só com linhas de erro. **Só o que falhou entra inteiro.**
- **Playwright grava em disco:** o agente lê caminho + erros de console +
  resultado. Nunca o snapshot completo.
- **Resumo por fatia:** commitada a fatia, o orquestrador guarda contrato,
  status e SHA.
- **Passo `null` não despacha nada.** **Fail-fast** na ordem barato→caro.

**Instrumentar em vez de acreditar na estimativa:** o relatório traz tokens por
fase e por agente.

---

## Estado, retomada, artefatos

`.ai/ship/state.md` com fase, fatia e status. `/ship` encontrando estado retoma
de onde parou.

```
.ai/ship/task-contract.md
.ai/ship/state.md
.ai/ship/golden/
.ai/ship/report.md
```

`.ai/` vai para `.git/info/exclude` (local) se ainda não estiver ignorado. Nunca
editar o `.gitignore` do repo.

---

## Veredito — três níveis

O nome do veredito diz **o que fazer**, não o estado interno do pipeline. Quem
lê está decidindo uma coisa só: abro o PR agora ou não?

```
PODE ABRIR O PR            o repositório permite prova forte, e ela veio:
                           regressão degrau 1 ou 2 com RED validado pelas
                           3 checagens, estático degrau 1 ou 2, testes
                           existentes verdes, evidência de comportamento
                           quando o diff toca tela, sem alto risco.

PODE ABRIR, COM RESSALVA   nada falhou. Só que este repositório não permite
                           provar tudo, e o teto está escrito:
                             regressão:     degrau 3 (golden master)
                             estático:      degrau 1 (msbuild)
                             comportamento: degrau 3 (roteiro manual)
                           A ressalva é falta de capacidade, não defeito —
                           e no degrau 3 ela diz também que a cobertura é a do
                           retrato gravado, não a da superfície da mudança.

NÃO ABRA AINDA             algo FALHOU, ficou incerto, ou é alto risco.
```

O problema da versão binária anterior: em repositório sem capacidade de
regressão, o rótulo de alerta seria constante — e sinal constante tem zero
bits. Com três níveis, `NÃO ABRA AINDA` volta a significar *problema*, e não
*ausência de capacidade*.

Alto risco: autenticação, autorização, banco/migration, API pública,
dependências, infraestrutura, diff acima do `hard` budget.

Relatório traz sempre: capacidade por eixo · resultado do gate RED e das 3
checagens · golden master (diferenças e explicação) · gate estático · evidência
de QA + roteiro · achados do auditor separados em *com repro* e *sem repro* ·
flaky detectado · passivo pré-existente · tokens por fase.

**O que foi provado fica separado do que foi inferido. Nunca substituir
evidência ausente por confiança do modelo.**

---

## Reuso

- `.claude/agents/bug-{investigator,implementer,auditor}.md` já existem. O
  `investigator` fica; `implementer` e `auditor` são generalizados ("bug
  contract" → "task contract") e o `auditor` passa a exigir repro executável.
  `/bugfix` atualiza as referências.
- `/bugfix` continua existindo sozinho para quando só o patch interessa.
- `/qa` como `delegate:` em repos .NET com projeto de teste.
- `/mutation` fora do caminho quente; o relatório aponta quando vale.
- `superpowers:verification-before-completion` é a regra de evidência antes de
  afirmação; não repetir no SKILL.md.

## Fora de escopo

Abrir PR, push, CI. Deploy, rollback, observabilidade. Worktrees. Instalar ou
atualizar dependência do projeto. Acessibilidade e i18n como gates.

---

## Casos de validação

Dois repositórios reais para exercitar o algoritmo do `/ship-init` — não são
configuração da spec.

**Node 18 + Express + Webix, JS puro, sem teste, sem lint, CI só build+deploy.**
Regressão degrau 2 via `node --test` — **verificado: no Node 18 é
`Stability: 1 - Experimental`**, e o coverage nativo não suporta exclusão de
arquivos nem source maps, logo `coverage.threshold` é recusado pelo init.
Estático: degrau 2 (`oxlint` efêmero, escopado ao diff) — `node --check` é
degrau 3 e não vale como gate. Comportamento degrau 2 com sessão LDAP salva.
Interpretador fora do PATH. Segredo em claro em config versionado.

**.NET Framework 4.8 + ASP.NET MVC5 + AngularJS, sem projeto de teste, sem CI
no master.** Regressão degrau 3: `dotnet test` é inviável (csproj clássico +
`packages.config`; o adapter é pacote NuGet), então **golden master** via
console runner fora da `.sln` ou script contra o app. Estático degrau 1
(`msbuild` — o compilador é o gate mais forte dos dois repos). Comportamento
degrau 2 ou 3 conforme NTLM. `ignore_dirty` obrigatório (`PNM.pubxml`
rastreado e editado por cada dev). Atenção: o `.csproj` do MVC5 clássico lista
arquivos explicitamente — arquivo novo exige editar o `.csproj`, que está na
lista negada. Fatia que precise de arquivo novo **para e pergunta**, não tenta.

Nos dois, o gate do `/ship` é o **único** que vai existir: não há CI que pegue o
que ele deixar passar.

---

## Base de evidência

Fontes que sustentam decisões específicas desta spec:

- Cheng et al., *Agentic Bug Reproduction for Effective APR at Google* —
  https://arxiv.org/abs/2502.01821 (28% de BRT plausível; 16% dos plausíveis
  testam outra coisa) → gate RED com 3 checagens, golden master como fallback
- Tyen et al., *LLMs cannot find reasoning errors...* —
  https://arxiv.org/pdf/2311.08516 (52,87%; mais chamadas → mais achados) →
  auditor consultivo
- Kamoi et al., *When Can LLMs Actually Correct Their Own Mistakes?* —
  https://arxiv.org/html/2406.01297v3 (auto-correção funciona com feedback
  externo confiável) → gate determinístico como espinha
- Cognition, *Don't Build Multi-Agents* —
  https://cognition.com/blog/dont-build-multi-agents → isolamento assimétrico
- Rigby & Bird, *Convergent Contemporary Software Peer Review Practices* —
  https://www.microsoft.com/en-us/research/wp-content/uploads/2016/02/rigby2013convergent.pdf
  (mediana 25–44 linhas) → `soft: 40`
- Google eng-practices, *Small CLs* —
  https://google.github.io/eng-practices/review/developer/small-cls.html →
  `counts: production`
- SmartBear/Cisco → `hard: 150` dentro do teto de eficácia
- Feathers, characterization test —
  https://en.wikipedia.org/wiki/Characterization_test → degrau 3 de regressão
- SpecBench (saturação de suíte visível) —
  https://arxiv.org/html/2605.21384v1 → trava de escrita no arquivo de teste
- Node 18 test runner —
  https://nodejs.org/dist/latest-v18.x/docs/api/test.html → Stability 1,
  limitações de coverage
- Playwright Test Agents — https://playwright.dev/docs/test-agents →
  delegação, e a ressalva de `init-agents` escrever no repo
- Chromium HTTP authentication —
  https://www.chromium.org/developers/design-documents/http-authentication/ →
  flags de allowlist para NTLM
- Aider, *Separating code reasoning and editing* —
  https://aider.chat/2024/09/26/architect.html → roteamento de modelo

### Acrescentado após a validação (2026-08-28)

- *Dynamic Cogeneration of Bug Reproduction Test in Agentic Program Repair* —
  https://arxiv.org/abs/2601.19066 (BRT plausível 35–40% em pass@20; dado um
  candidato vermelho, só **0,45–0,53** de chance de ser plausível; nomeia
  *fix-BRT interference*) → o implementer nunca escreve o teste; checagens 2 e 3
  do gate RED
- *SWE-Mutation* — https://arxiv.org/abs/2605.22175 (63,7% de detecção de
  mutação e 29,8% de VRR com `Pass@1` acima de 90%; teste humano dá +36,17%
  relativo) → golden master promovido a instrumento de primeira classe
- *Rethinking the Value of Agent-Generated Tests* —
  https://arxiv.org/abs/2602.07900 (escrever teste é **hábito de processo**, não
  alavanca de sucesso: intervenção mudou o comportamento em ~65% das tarefas sem
  efeito estatístico no resultado; desencorajar poupa **32–49% de token de
  input** por 1,8–2,6% de sucesso) → um único teste dirigido, escrito pelo
  orquestrador, e nunca teste-por-hábito do implementer
- *Effective Strategies for Asynchronous SE Agents* (CAID) —
  https://arxiv.org/abs/2603.21489 (isolamento físico por worktree e integração
  test-gated; dobrar o orçamento de iteração de um agente só **não** ajuda;
  paralelismo excessivo piora; multi-agente custa mais sem reduzir wall-clock)
  → confirma pipeline sequencial com gate, e o teto de 3 agentes por run
- *Code Review Agent Benchmark* — https://arxiv.org/abs/2603.23448 (falso
  positivo: 37% comportamento errado não detectado, **32% falta de contexto de
  código**) → auditor sem raciocínio do implementer, mas **com** acesso ao repo
- *LLM-as-a-Judge reliability* —
  https://www.adaline.ai/blog/llm-as-a-judge-reliability-bias (nenhum juiz
  uniformemente confiável; >50% de erro em benchmarks difíceis; painéis com
  consenso) → auditor consultivo, e todo achado com `Repro:` executado
- *Refute-or-Promote: adversarial stage-gated multi-agent review* —
  https://arxiv.org/abs/2604.19049 (portões sequenciais de refutar/promover têm
  precisão maior que revisor adversarial único) → convergente com o desenho
  atual, e é a direção se um dia o auditor virar mais de um
- Roteamento de modelo, dados de produção —
  https://www.morphllm.com/multi-agent-model-routing (~30% planejamento / ~70%
  execução; 4× de redução mediana no lado da execução; COPE: planejador maior
  melhora executor menor, e o orquestrador tem piso de capacidade) → base da
  comparação que mostrou a distribuição do `/ship` **invertida** (76/24)

### Não verificado

- Taxa real de falso positivo/negativo de auditor adversarial LLM sobre diffs
  reais. Os números acima são proxies. Uma execução com zero achados e zero
  falso positivo é n=1, não é taxa. Continua sendo a maior incerteza, e a razão
  de o auditor ser consultivo em vez de gate.
- Custo em token de handoff por arquivo vs. transcript.
- Versão do Playwright que introduziu os Test Agents (a doc não declara).
- Se `haiku` sustenta o papel de implementer com contrato completo, ou se o
  retrabalho come a economia.
- Se o gatilho por risco para a fase 5 perde defeito real. O único dado contra
  é o achado pré-existente que o auditor trouxe no `run-01` numa fatia que o
  gatilho teria pulado.
- Custo do orquestrador. Não instrumentado, e é o único componente sem número.
