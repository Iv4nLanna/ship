# /ship — pipeline de desenvolvimento com gates verificáveis

Data: 2026-08-28
Status: spec aprovada para plano de implementação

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

Nada mais. Sem flag de tipo, sem modo, sem pergunta de setup no meio do
trabalho.

`/ship` sem `.ai/pipeline.yml` **para na primeira linha** e manda rodar
`/ship-init`. Nunca improvisa comandos.

## Onde vive

```
~/.claude/skills/ship/SKILL.md
~/.claude/skills/ship-init/SKILL.md
~/.claude/agents/{planner,investigator,implementer,reviewer,qa-verifier,auditor}.md
```

Global. A única coisa por repositório é `.ai/pipeline.yml`.

Este repositório (`skill bugfixer`) é a bancada de desenvolvimento; o destino é
`~/.claude`.

---

## Modelo de capacidade

O coração da flexibilidade. O pipeline não conhece stacks — conhece três
capacidades, cada uma com uma escada de degraus. `/ship-init` desce a escada
**executando** cada candidato para confirmar, nunca deduzindo.

### Regressão

| degrau | o que é | resultado |
|---|---|---|
| 1 | runner de teste do projeto | teste **commitado** |
| 2 | runner nativo da linguagem, zero dependência (`node --test`, `go test`, `python -m unittest`, `dotnet test`) | teste **commitado** |
| 3 | runner efêmero montado fora da árvore | evidência, morre com o run |
| 4 | nenhum | sem gate RED, declarado no relatório |

### Estático

| degrau | o que é |
|---|---|
| 1 | compilador / typecheck do projeto (`msbuild`, `tsc`, `go build`, `mypy`) |
| 2 | checagem de sintaxe nativa (`node --check`, `py_compile`, `php -l`) |
| 3 | linter efêmero, escopado ao diff |
| 4 | nenhum |

### Comportamento

| degrau | o que é |
|---|---|
| 1 | E2E do projeto |
| 2 | Playwright efêmero (web) |
| 3 | roteiro de validação manual escrito |

O degrau 3 de comportamento **nunca falta**. Mesmo sem automação nenhuma, o
pipeline entrega o roteiro que o usuário vai seguir.

O veredito final reporta o degrau alcançado em cada eixo. É assim que o mesmo
pipeline serve um repo com suíte completa e um repo sem nada, sem mentir em
nenhum dos dois.

---

## `/ship-init`

Roda uma vez por repositório. Interativo por design — é o único momento em que
descoberta acontece.

1. Detecta linguagem, framework, gerenciador de pacote pelos manifestos presentes.
2. Para cada capacidade, desce a escada **executando** o candidato. Comando que
   não roda limpo não entra no YAML.
3. Lê a convenção de commit de `git log --oneline -30`.
4. Mede o tamanho típico de commit com `git log --stat -20` e propõe o
   `slice_budget`.
5. Identifica branches compartilhadas e arquivos que sujam a árvore
   permanentemente.
6. Pergunta o que não conseguiu decidir — incluindo: **commitar arquivos de
   teste neste repo?** (só quando a regressão está no degrau 1 ou 2).
7. Escreve `.ai/pipeline.yml`. Você revisa e commita.

Não instala nada. Não altera nada além de criar o YAML.

---

## `.ai/pipeline.yml`

```yaml
stack: <descrição livre>
interpreter: <caminho explícito quando o binário não resolve no PATH>

# Cada passo: check + mode. mode = project | ephemeral | null
# null exige motivo escrito. Ausência não é permitida — o init pergunta.
format:    { check: "...", fix: "...", mode: project }
lint:      { check: "...", fix: "...", mode: ephemeral }
typecheck: { check: "...", mode: project }
test:      { check: "...", mode: project, commit_tests: true }
coverage:  { check: "...", threshold: 80, mode: project }
e2e:       { check: "...", mode: ephemeral, when: "src/client/**" }
docs:      null   # motivo: <obrigatório quando null>

conventions:
  docs: ["ARCHITECTURE.md"]
  exemplars: ["src/services/Exemplo.cs"]   # "faça parecido com isto"

app:
  start: "..."          # ou null se sobe à mão
  url:   "..."
  requires: ["VPN", "banco X"]             # informativo, aparece no relatório

qa:
  kind: web             # web | desktop | none
  auth: none            # none | form | windows_integrated
  storage_state: "<fora do repo>"          # sessão salva
  seed: "..."           # como criar o dado necessário; null = depende do que existe

slice_budget:
  soft: 40              # acima disso, TENTA fatiar
  hard: 150             # acima disso, precisa justificar por escrito
  counts: production    # teste não entra na conta

protected_branches: [master, main, develop, qas, homolog]
ignore_dirty: []        # arquivos rastreados que cada dev edita e sempre sujam
secrets_never_echo: []  # caminhos que nunca aparecem em relatório ou artefato
commit_convention: "<formato observado no git log>"
```

Regra estruturante: **`null` é declaração sua, com motivo. Ausente não é
"não aplicável".** Não existe `NOT_AVAILABLE` por dedução do modelo — é esse o
buraco que faz pipeline agnóstico virar gate de mentira.

---

## Agentes

Seis definidos. **Nunca mais de cinco num run** — `planner` e `investigator`
são exclusivos entre si.

| agente | papel | modelo | recebe |
|---|---|---|---|
| `planner` | feature: objetivo → critérios de aceitação + fatiamento | forte | objetivo, YAML, código |
| `investigator` | bug: reproduzir, causa raiz, `FACT/HYPOTHESIS/UNKNOWN` | forte | ticket + imagens, YAML |
| `implementer` | menor mudança que verdeja o teste | barato | contrato + teste falhando |
| `reviewer` | arquitetura, padrões do repo, simplificação | barato | diff da fatia + vizinhos + exemplars |
| `qa-verifier` | evidência de comportamento + roteiro de validação | barato | contrato, app rodando |
| `auditor` | provar que está errado | forte | evidência apenas, diff inteiro |

### Roteamento de modelo

Princípio: **onde existe verificação determinística depois, cabe modelo barato.
Onde o agente é o último portão, não cabe.**

`implementer` é quem mais roda e é o mais protegido (RED→GREEN, gate estático,
reviewer, auditor). Maior volume, menor risco.

### Isolamento

O mecanismo de qualidade não são os agentes — é o que eles **não** recebem:

- `implementer` não vê a investigação → não herda hipótese errada, confirma no código.
- `auditor` não vê o `implementer` → julga artefato, não explicação convincente.
- Todo handoff é **arquivo**, nunca transcript.

Agente que recebe o raciocínio do anterior concorda com ele. É assim que cinco
agentes viram um só, com cinco vezes o custo.

### Orquestrador

É a **sessão principal**, não um subagente.

Faz ele mesmo: ler o YAML, rodar comandos, travas mecânicas, escrever o teste
RED, commitar, escrever o relatório, e **falar com o Ivan**.

Despacha: os seis acima.

Duas razões: o estado das fases fica visível e interrompível; e **só o
orquestrador pergunta**. Subagente que pede orientação vira seis interrupções
descoordenadas na mesma tarefa — quando um agente encontra ambiguidade, devolve
a pergunta ao orquestrador, que junta tudo e pergunta uma vez.

---

## Fluxo

```
fase 0   contrato do repo
         lê .ai/pipeline.yml · sem arquivo → PARA
         trava: branch protegida → PARA e pede branch
         trava: árvore suja fora de ignore_dirty → PARA e pergunta
         retoma de .ai/ship/state.md se existir

fase 1   classificação (orquestrador, sem agente — uma linha)

  bug ──→ INVESTIGATOR
          separa OBSERVADO (evidência) de CONCLUÍDO (teoria do usuário)
          lê o print: tela, mensagem literal, dados, hora, versão
          grep da string literal do erro no código   ← maior retorno do fluxo
          GATE: REPRODUCED · NOT_REPRODUCED · INSUFICIENTE
          → contrato só fecha depois dele

  feature ─→ PLANNER
          critérios de aceitação observáveis + fatiamento
          GATE: ambiguidade de produto → PERGUNTA

fase 2   contrato → .ai/ship/task-contract.md

┌── por fatia, sequencial ───────────────────────────────────────┐
│  a  teste RED (orquestrador, a partir dos critérios do contrato)│
│     GATE: tem que FALHAR no código atual                        │
│           passou? critério fraco → volta à fase 1               │
│  b  IMPLEMENTER    menor mudança que verdeja                    │
│  c  REVIEWER       máx 1 volta ao implementer                   │
│  d  re-roda o teste da fatia (obrigatório após ajuste do c)     │
│  e  commit atômico: teste + implementação juntos, verde sozinho │
└────────────────────────────────────────────────────────────────┘

fase 3   commit "style:"   autofix separado do lógico
fase 4   gate estático + suíte completa + coverage (uma execução)
fase 5   QA-VERIFIER       evidência + roteiro de validação
fase 6   AUDITOR           diff inteiro, evidência apenas
         reparo: máx 2 ciclos, sempre COMMIT NOVO (fix:), nunca amend
fase 7   docs (se declarado) + relatório → PARA
```

Fatia N falha irremediavelmente: fatias 1..N-1 ficam commitadas e verdes. O
relatório diz o que entregou e o que não. Trabalho bom não se perde por causa
do ruim.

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

### Estado `INSUFICIENTE`

Terceiro resultado da fase 1 no ramo bug. **PARA. Nada é implementado.** Entrega
perguntas para o Ivan levar ao usuário.

Regra que decide se isso ajuda ou atrapalha: **só pergunta o que não deu para
descobrir sozinho.** Antes de escrever qualquer pergunta, o investigator olhou
log, banco, código e histórico. Perguntar o que estava no log queima
credibilidade com o usuário.

Formato: fechadas, em linguagem de usuário, no máximo cinco, ordenadas por
quanto cada uma estreita a busca, cada uma com **por que importa** — para o
Ivan poder cortar as que não valem o incômodo.

---

## Fatiamento e commits atômicos

O default é **não fatiar**. O planner precisa de motivo para cortar.

```
FATIA quando:  mais de um critério de aceitação independente
               a fatia estoura o soft budget
               mistura camadas (migration + API + tela)

NÃO FATIA:     um critério, dentro do budget → um commit, sem ritual
```

Três regras que fazem o commit ser atômico de verdade:

- **Teste e implementação no mesmo commit.** Commit com teste vermelho quebra
  `git bisect`. Cada commit é verde sozinho.
- **Autofix nunca entra em commit lógico.** Formatação misturada com lógica
  destrói a revisão. Vai para commit `style:` próprio, mesmo em mudança pequena.
- **Atomicidade ganha do orçamento.** Se cortar em `soft` produz commit que não
  fica verde sozinho, a fatia passa e o planner escreve o motivo no contrato.

Mensagem de commit segue `commit_convention` do YAML.

---

## Reviewer

Separado do auditor de propósito — perguntas e entradas diferentes:

| | pergunta | recebe | quando |
|---|---|---|---|
| reviewer | "é a menor forma disso, e segue a arquitetura daqui?" | diff da fatia + arquivos vizinhos + exemplars | por fatia, antes do commit |
| auditor | "consigo provar que está errado?" | evidência apenas, diff inteiro | uma vez, no fim |

Fundir os dois dá revisão mole. O que separa revisão útil de slop é a entrada:
o reviewer precisa ver **como este projeto já faz a coisa**, senão só recita
boas práticas genéricas.

Critérios, nesta ordem:

```
1  já existe no repo?  reusa, não reescreve
2  a plataforma/stdlib já faz isso?  usa
3  dá para deletar em vez de adicionar?
4  segue o padrão do arquivo vizinho ou inventou um novo?
5  abstração com um único uso?  remove
6  camada/dependência atravessada?  bloqueia
```

Duas travas para não virar ruído: **só aponta dentro do diff** (sugerir
refatorar código intocado é scope creep disfarçado de qualidade) e **pode
devolver "nada"** — reviewer que sempre acha algo é reviewer que se ignora.
Mudança pequena, revisão curta.

---

## QA-verifier

Não é "mais um check" — é o **ensaio da aprovação manual do usuário**. Se o
usuário vai abrir o sistema e clicar, o pipeline faz isso antes, pelo mesmo
caminho.

Entregável principal não é PASS/FAIL, é o roteiro:

```markdown
## Roteiro de validação em QA

1. Entre em Clientes → Consulta
2. Abra um cliente sem endereço cadastrado
3. Clique em Salvar
   ✔ esperado: salva e mostra "Cliente atualizado"
   ✘ antes da correção: erro "Objeto não instanciado"

evidência: antes.png · depois.png · trace.zip
```

Em linguagem de usuário, com as palavras e nomes de tela do ticket original —
o usuário reconhece o próprio caso e aprova sem tradução. Nada de
`POST /api/customers`: ele não vai chamar endpoint, vai clicar.

**Antes e depois do mesmo script.** No ramo bug, o script de reprodução do
investigator (que falha) é o mesmo que o qa-verifier roda depois do fix. Um
arquivo, duas execuções, prova visual dos dois lados.

**Sem tocar no repo:** config e specs de Playwright vão para o scratch,
browsers no cache global. O custo é honesto e vai no relatório: esse teste
morre com o run. Conta como `EVIDÊNCIA`, nunca como cobertura de regressão.

`kind: desktop` ou app que não sobe → `qa-verifier` indisponível, **mas o
roteiro é escrito assim mesmo**, sem screenshot. Automação some, entregável não.

Mudança que toca tela sem evidência visual → `HUMAN REVIEW`, sempre. Não existe
`READY` sem verificar exatamente aquilo que a aprovação final verifica.

---

## Gate estático (fase 4)

Ordem barato → caro. Fail-fast economiza tempo **e** token.

```
1  format --fix        mexe no código
2  lint --fix          mexe no código
3  lint --check        re-verifica: autofix de lint é PARCIAL
4  typecheck / compilar
5  test + coverage     UMA execução, coverage ligado
6  e2e                 só se o diff casa com `when:`
```

`format --check` não existe: o `--fix` já corrige tudo que detecta.
`lint --check` existe e é obrigatório, porque autofix de lint deixa resto.

**Autofix nunca roda depois do auditor** — senão ele auditou outro código. E o
**diff do autofix entra no relatório**: correção automática silenciosa é como
bug entra.

**Checks efêmeros rodam escopados ao diff.** Linter novo em repo legado produz
milhares de achados que não são seus. Filtra pelas linhas que o diff tocou; o
resto vai ao relatório como "passivo pré-existente, não tratado" e não segura
nada.

### Flaky

```
falhou → roda mais UMA vez
         falhou de novo → FALHOU de verdade
         passou         → FLAKY: nome no relatório,
                          não conta como aprovado nem reprovado
```

Duas execuções detectam instabilidade sem mascarar falha real. "Roda até
passar" é como pipeline aprende a mentir.

Sem isso, um teste que pisca faz o pipeline mandar o implementer consertar
código que estava certo — e na pior versão ele afrouxa a asserção para verdejar.

---

## Travas mecânicas

Lista negada, verificada por comando. Não é regra de prosa: modelo esquece
instrução, lista negada não.

### Nunca publicar

```
git push · git push --force · gh pr create · gh pr merge · gh release
qualquer push para branch de QA / homolog / develop / master
```

`/ship` termina em commit local + relatório. O PR é do Ivan, à mão, depois de
ler o relatório.

### Nunca engolir trabalho alheio

```
git add -A · git add .
```

Sempre caminho explícito. Árvore suja fora de `ignore_dirty` no início → para e
pergunta.

### Nunca alterar o que os outros consomem

Ao fim de cada fase, `git status --porcelain` contra:

```
package.json · package-lock/pnpm-lock/yarn.lock · .csproj · packages.config
.config/dotnet-tools.json · requirements.txt · pyproject · go.mod/go.sum
Dockerfile · workflows de CI · config de lint do projeto
```

Um hit = STOP imediato, não nota no relatório final.

**A linha não é "instalar", é "deixar rastro".** Ferramenta efêmera é
permitida: `npx --yes`, `dotnet tool install --tool-path <scratch>`, `uvx`,
`go run tool@ver`. Restaurar é permitido: `npm ci`, `dotnet restore`,
`go mod download` respeitam o lockfile. `npm install` puro **não** — pode
reescrever o lock.

### Nunca vazar segredo

Caminhos em `secrets_never_echo` nunca aparecem em relatório, contrato ou
artefato — nem o valor de nenhuma senha lida deles. Repositório de cliente
frequentemente tem credencial versionada em claro; os agentes vão ler esses
arquivos.

---

## Custo de token

Estimativa, não medição: tarefa média sem reparo fica entre 300k e 600k tokens
de input somando orquestrador e agentes; ~3–5× uma implementação direta no
chat. O custo **escala com o tamanho da mudança** — correção de 12 linhas cai
na regra de parsimônia e não paga o preço cheio.

Drenos, do maior para o menor:

1. contexto frio por subagente (cada um redescobre o mesmo código)
2. loop por fatia (N fatias × 2 despachos)
3. saída de ferramenta no orquestrador (entra e **fica** até o fim)
4. loop de reparo
5. Playwright (snapshot de DOM e trace são enormes)

Mitigações, nenhuma toca em gate:

- **Roteamento de modelo por papel** (tabela de agentes). Maior alavanca.
- **Lista de arquivos em vez de exploração**: `implementer` e `reviewer`
  começam pela seção *Relevant files* do contrato.
- **Saída filtrada**: `git diff --stat` antes de `git diff`; reporter compacto;
  build só com linhas de erro. **Só o que falhou entra inteiro.** Suíte verde de
  800 testes é uma linha.
- **Playwright grava em disco**: o agente lê caminho + erros de console +
  resultado. Nunca o snapshot completo.
- **Resumo por fatia**: fatia commitada, o orquestrador guarda contrato, status
  e SHA; detalhe fica em arquivo.
- **Passo `null` não despacha nada.**
- **Fail-fast** na ordem barato→caro.

O isolamento por arquivo, decidido por qualidade, é também a versão barata:
passar transcript custaria mais e produziria concordância em vez de revisão.

**Instrumentar em vez de acreditar na estimativa:** o relatório traz tokens por
fase e por agente. Depois de cinco execuções reais, o número é dele.

---

## Estado e retomada

`.ai/ship/state.md` com fase, fatia e status, atualizado a cada transição.
`/ship` encontrando estado retoma de onde parou — run longo é interrompido por
contexto, erro ou pelo próprio Ivan, e recomeçar do zero com fatias já
commitadas confunde.

## Artefatos

```
.ai/ship/task-contract.md
.ai/ship/state.md
.ai/ship/report.md
```

`.ai/` vai para `.git/info/exclude` (local, não rastreado) se ainda não estiver
ignorado. Nunca editar o `.gitignore` do repo.

---

## Veredito

Reporta o **degrau alcançado** em cada eixo, não só passou/falhou:

```markdown
## Capacidade verificada
Regressão:      TESTE COMMITADO | EVIDÊNCIA EFÊMERA | NENHUMA
Estático:       COMPILADO | SINTAXE | LINT NO DIFF | NENHUM
Comportamento:  E2E | PLAYWRIGHT EFÊMERO | ROTEIRO MANUAL

## Resultado
Reprodução / critérios de aceitação
Gate RED (falhou antes → passou depois)
Testes existentes
Gate estático
Evidência de QA + roteiro
Auditor: PASS | FAIL
Flaky detectado
Passivo pré-existente não tratado
Tokens por fase

## Decisão
READY FOR REVIEW | HUMAN REVIEW
```

`READY FOR REVIEW` exige **todos**: regressão no degrau 1 ou 2 com RED→GREEN,
testes existentes verdes, o degrau estático mais alto disponível passando
(degrau 4 = sem estático = nunca READY), evidência de comportamento quando o
diff toca tela, auditor PASS, nenhuma condição de alto risco.

Consequência prática: repositório sem runner e sem compilador **nunca** produz
`READY`. Está correto — o pipeline não tem como provar nada ali, e dizer o
contrário seria exatamente a falha que ele existe para impedir.

Alto risco: autenticação, autorização, banco/migration, API pública,
dependências, infraestrutura, diff acima do `hard` budget.

Qualquer outra coisa: `HUMAN REVIEW`, com o que foi **provado** separado do que
foi apenas **inferido**.

**Nunca substituir evidência ausente por confiança do modelo.**

---

## Reuso

Não reimplementar — compor:

- `.claude/agents/bug-{investigator,implementer,auditor}.md` já existem. O
  `investigator` fica intacto; `implementer` e `auditor` são generalizados
  (trocar "bug contract" por "task contract") e passam a servir os dois skills.
  `/bugfix` atualiza as duas referências.
- `/bugfix` continua existindo sozinho para quando só o patch interessa.
- `/qa` como `delegate:` no YAML em repos .NET com projeto de teste.
- `/mutation` fica fora do caminho quente. O relatório aponta:
  "cobertura mede execução, não detecção; rode `/mutation` no módulo X".
- `superpowers:verification-before-completion` é a regra de evidência antes de
  afirmação; não repetir no SKILL.md.

## Fora de escopo

- Abrir PR, push, acompanhar CI.
- Deploy, rollback, observabilidade.
- Worktrees.
- Instalar ou atualizar qualquer dependência do projeto.

## Casos de validação

Dois repositórios reais para exercitar o algoritmo do `/ship-init` — não são
configuração da spec:

**Node 18 + Express + Webix, JS puro, sem teste, sem lint, CI só build+deploy.**
Exercita: regressão degrau 2 (`node --test` é stdlib), estático degrau 2
(`node --check`) + degrau 3 (`oxlint` efêmero), comportamento degrau 2
(Playwright com sessão LDAP salva). Interpretador fora do PATH. Segredo em
claro em config versionado.

**.NET Framework 4.8 + ASP.NET MVC5 + AngularJS, sem projeto de teste, sem CI
no master.** Exercita: regressão degrau 4 (criar projeto de teste alteraria
`.sln` e `packages.config`), estático degrau 1 (`msbuild` — o compilador é o
gate), comportamento degrau 2 ou 3 conforme Windows Integrated Auth.
`ignore_dirty` obrigatório (`PNM.pubxml` rastreado e editado por cada dev).

Nos dois, o gate do `/ship` é o **único** que vai existir: não há CI que pegue o
que ele deixar passar.

## Incerteza aberta

Playwright contra IIS Express com Windows Integrated Auth: Chromium com perfil
limpo pode não negociar NTLM, e há perfil XGT por cima. Spike de 10 minutos
(`npx playwright codegen`) antes de assumir degrau 2 nesse tipo de repo.
