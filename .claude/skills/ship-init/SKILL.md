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
go test ./... -list ".*" 2>&1 | head -5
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
# exemplo Node — script em .ai/ship/, que já está fora do git
golden:
  mode: project
  record: "node .ai/ship/golden.js --out .ai/ship/golden/antes.json"
  replay: "node .ai/ship/golden.js --out .ai/ship/golden/depois.json"
  compare: "diff .ai/ship/golden/antes.json .ai/ship/golden/depois.json"
```

```yaml
# exemplo .NET Framework — console fora da .sln, referenciando a DLL compilada
golden:
  mode: ephemeral
  record: ".ai/ship/golden.exe --dll bin/MinhaApp.Negocio.dll --out .ai/ship/golden/antes.json"
  replay: ".ai/ship/golden.exe --dll bin/MinhaApp.Negocio.dll --out .ai/ship/golden/depois.json"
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

Golden master que só roda com runner efêmero é degrau 3 no **instrumento** e 4 na
**origem do executor**. Registre os dois, e faça o teto do veredito seguir o mais
baixo: nada versionado significa que nenhuma tarefa futura herda a proteção.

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

Tudo que aparece em `git status --porcelain` e vai continuar aparecendo amanhã
→ `ignore_dirty`. São dois casos, e os dois travam o `/ship` na fase 0:

```
 M  rastreado e editado por cada dev   perfil de publicação, .user, caminho local
 ?? untracked permanente               manifesto/ferramenta que ninguém commitou
```

Não julgue se *deveria* estar versionado — isso é decisão do dono do repo, não
do init. Liste o que está lá. Sem isso o `/ship` trava na primeira execução,
todo dia.

Credencial versionada em claro (`config/*.yaml`, `Web.config`, `.env`
rastreado) → `secrets_never_echo`.

## 5. Escrever

Escreva `.ai/pipeline.yml` neste formato:

```yaml
stack: <descrição livre>
interpreter: <caminho explícito quando o binário não resolve no PATH>

# mode = project | ephemeral | null.  null exige motivo escrito.
format:    { check: "...", fix: "...", mode: project }
lint:      { check: "...", fix: "...", mode: ephemeral }
typecheck: { check: "...", mode: project, gate: true }
test:      { check: "...", mode: project, commit_tests: true }
golden:    { record: "...", replay: "...", compare: "...", mode: project }
coverage:  { check: "...", threshold: 80, mode: project }
e2e:       { check: "...", mode: ephemeral, when: "src/client/**" }
security:  { check: "/security-review", when: "auth|login|token|senha|upload" }
audit:     on_risk              # always | on_risk | never — fase 5 do /ship;
                                # never exige motivo escrito, como qualquer null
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

Regras de preenchimento:

- Todo passo tem `mode`: `project` | `ephemeral` | `null`.
- **`null` exige motivo escrito.** Ausência não é permitida — se você não
  decidiu, pergunte. Ausente não é "não aplicável": é esse o buraco que faz
  pipeline agnóstico virar gate de mentira.
- Nunca escreva credencial no YAML. Só o nome da variável de ambiente.

Adicione `.ai/` ao `.git/info/exclude` se ainda não estiver ignorado. **Nunca**
edite o `.gitignore` do repositório.

## 6. Relatar

Tabela: capacidade | degrau alcançado | comando | como você confirmou.

Depois, em uma frase: qual o veredito máximo que este repositório permite ao
`/ship`, e por quê. Se for "PODE ABRIR, COM RESSALVA", diga desde já — o Ivan
precisa saber disso antes de usar, não depois da primeira tarefa.
