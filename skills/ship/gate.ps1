<#
.SYNOPSIS
  gate.ps1 - travas mecanicas de estado do /ship (via rapida).

.DESCRIPTION
  Consolida em uma unica chamada as travas que o SKILL.md definia como comandos
  soltos. Exit code binario: o orquestrador nao interpreta, so trata violacao.

  Uso:
    gate.ps1                              checagens estaticas (fase 0 e por fatia)
    gate.ps1 -LockTests -TestPaths a,b    trava hash do teste ANTES do implementer
    gate.ps1 -CheckTests                  verifica hash DEPOIS do implementer

  Exit: 0 verde (aviso nao reprova) | 1 violacao | 2 erro de configuracao.

  Nada aqui instala dependencia nem escreve fora de .ai/ (que vive no
  .git/info/exclude). O script mora no skill global; no repositorio do cliente
  ele deixa apenas o hash em .ai/ship/.

  Compativel com Windows PowerShell 5.1 e PowerShell 7+. Sem modulos externos.
#>
[CmdletBinding()]
param(
  [switch]$LockTests,
  [switch]$CheckTests,
  [string[]]$TestPaths,
  [string]$YamlPath = ".ai/pipeline.yml",
  [string]$HashFile = ".ai/ship/test-hashes.txt"
)

$ErrorActionPreference = 'Stop'
$script:violations = @()
$script:warnings = @()

function Fail([string]$m) { Write-Output "FALHOU  $m"; $script:violations += $m }
function Warn([string]$m) { Write-Output "AVISO   $m"; $script:warnings += $m }
function Ok([string]$m)   { Write-Output "OK      $m" }

# ---------------------------------------------------------------- repositorio
# EAP=Stop faz stderr de comando nativo virar excecao no PS 5.1; para o probe
# de repositorio, rode com EAF Continue e restaure depois.
$ErrorActionPreference = 'Continue'
$top = git rev-parse --show-toplevel 2>$null
if ($LASTEXITCODE -ne 0 -or -not $top) {
  Write-Output "FALHOU  cwd nao esta dentro de um repositorio git"
  exit 2
}
$ErrorActionPreference = 'Stop'
Set-Location $top

# ------------------------------------------------- pipeline.yml (parse simples)
# O schema e fixo e gerado pelo /ship-init: campos de interesse sao de nivel de
# topico ou inline list. Regex por linha basta; um parser de YAML aqui seria
# dependencia nova, e o gate nao instala nada.
$script:yaml = @()
$temYaml = Test-Path $YamlPath
if ($temYaml) { $script:yaml = Get-Content $YamlPath }

function Yaml-InlineList([string]$key) {
  foreach ($line in $script:yaml) {
    if ($line -match ('^\s*' + [regex]::Escape($key) + ':\s*\[(.*)\]\s*(#.*)?$')) {
      return @($Matches[1] -split ',' | ForEach-Object {
        $_.Trim().Trim('"').Trim("'")
      } | Where-Object { $_ })
    }
  }
  return @()
}

function Yaml-Int([string]$key) {
  foreach ($line in $script:yaml) {
    if ($line -match ('^\s*' + [regex]::Escape($key) + ':\s*(\d+)\s*(#.*)?$')) {
      return [int]$Matches[1]
    }
  }
  return $null
}

# --------------------------------------------------------------- modo trava hash
if ($LockTests -or $CheckTests) {
  $dirHash = Split-Path $HashFile -Parent
  if (-not (Test-Path $dirHash)) {
    New-Item -ItemType Directory -Path $dirHash -Force | Out-Null
  }

  if ($LockTests) {
    if (-not $TestPaths -or @($TestPaths).Count -eq 0) {
      Write-Output "FALHOU  -LockTests exige -TestPaths"
      exit 2
    }
    $linhas = @()
    foreach ($p in $TestPaths) {
      if (-not (Test-Path $p)) { Fail "teste nao encontrado: $p"; continue }
      $h = (Get-FileHash -Path $p -Algorithm SHA256).Hash
      $rel = Resolve-Path -Relative $p
      $linhas += "$h  $rel"
      Ok "hash travado: $rel"
    }
    if ($script:violations.Count -gt 0) { exit 1 }
    Set-Content -Path $HashFile -Value $linhas -Encoding ASCII
    Write-Output "gate: hash(es) gravados em $HashFile"
    exit 0
  }

  if ($CheckTests) {
    if (-not (Test-Path $HashFile)) {
      Write-Output "FALHOU  $HashFile nao existe - rode -LockTests antes de despachar o implementer"
      exit 2
    }
    foreach ($linha in Get-Content $HashFile) {
      if (-not $linha.Trim()) { continue }
      $partes = $linha -split '\s+', 2
      $hashEsperado = $partes[0]
      $caminho = $partes[1].Trim()
      if (-not (Test-Path $caminho)) {
        Fail "teste sumiu: $caminho (deletado ou renomeado pelo implementer)"
        continue
      }
      $hashAtual = (Get-FileHash -Path $caminho -Algorithm SHA256).Hash
      if ($hashAtual -eq $hashEsperado) { Ok "teste intocado: $caminho" }
      else { Fail "teste ALTERADO pelo implementer: $caminho" }
    }
    if ($script:violations.Count -gt 0) { exit 1 }
    Write-Output "gate: travas de hash verificadas"
    exit 0
  }
}

# ------------------------------------------------------------- checagens static
# 0. pipeline.yml existe — sem contrato nao ha gate
if (-not $temYaml) {
  Write-Output "FALHOU  .ai/pipeline.yml ausente - rode /ship-init primeiro"
  exit 2
}
Ok ".ai/pipeline.yml encontrado"

# 1. branch protegida
$branch = (git rev-parse --abbrev-ref HEAD).Trim()
$protegidas = Yaml-InlineList 'protected_branches'
if (-not $protegidas -or @($protegidas).Count -eq 0) { $protegidas = @('master', 'main') }
if ($protegidas -contains $branch) {
  Fail "branch protegida ('$branch') - crie uma branch de trabalho"
} else {
  Ok "branch de trabalho: $branch"
}

# 2. arquivos protegidos mexidos na arvore
$ignoreDirty = Yaml-InlineList 'ignore_dirty'
$padraoProtegidos = 'package(-lock)?\.json|pnpm-lock|yarn\.lock|\.csproj|\.slnx?|packages\.config|dotnet-tools\.json|requirements\.txt|pyproject|go\.(mod|sum)|Dockerfile|\.github/workflows|azure-pipelines'
$porcelain = git status --porcelain
$mexidos = @()
foreach ($linha in $porcelain) {
  if ($linha -notmatch '^\s{0,2}(\?\?|[MAD])\s+(.+)$') { continue }
  $caminho = $Matches[2].Trim().Trim('"')
  if ($caminho -like '.ai/*' -or $caminho -like '.ai\*') { continue }
  $ehIgnorado = $false
  foreach ($ig in $ignoreDirty) { if ($caminho -like "$ig*") { $ehIgnorado = $true; break } }
  if ($ehIgnorado) { continue }
  if ($caminho -match $padraoProtegidos) { $mexidos += $caminho }
}
if ($mexidos.Count -gt 0) {
  Fail ("rastro em arquivo protegido: " + ($mexidos -join ', ') + " - reverta (git checkout -- <caminho>)")
} else {
  Ok "nenhum arquivo protegido mexido"
}

# 3. segredo no diff de trabalho (linhas adicionadas)
$padroesSegredo = @('password', 'senha', 'PASSWORD=', 'Bearer ', 'USER ID=', 'api[_-]?key\s*[:=]', 'secret\s*[:=]')
foreach ($s in (Yaml-InlineList 'secrets_never_echo')) { $padroesSegredo += [regex]::Escape($s) }
$diff = git diff HEAD 2>$null
$achados = @()
foreach ($linha in $diff) {
  if ($linha -notmatch '^\+') { continue }
  $conteudo = $linha.Substring(1)
  foreach ($p in $padroesSegredo) {
    if ($conteudo -match $p) {
      $t = $conteudo.Trim()
      $achados += $t.Substring(0, [Math]::Min(80, $t.Length))
      break
    }
  }
}
if ($achados.Count -gt 0) {
  Fail ("possivel segredo no diff (" + $achados.Count + " linha(s)) - primeira: " + $achados[0])
} else {
  Ok "nenhum padrao de segredo no diff"
}

# 4. tamanho do diff vs slice_budget
$soft = Yaml-Int 'soft'
$hard = Yaml-Int 'hard'
if (-not $soft) { $soft = 40 }
if (-not $hard) { $hard = 150 }
$stat = (git diff HEAD --shortstat) -join ' '
$nLinhas = 0
if ($stat -match '(\d+) insertion') { $nLinhas += [int]$Matches[1] }
if ($stat -match '(\d+) deletion')  { $nLinhas += [int]$Matches[1] }
if ($nLinhas -eq 0) {
  Ok "arvore limpa contra HEAD (nada por medir)"
} elseif ($nLinhas -gt $hard) {
  Fail "diff com $nLinhas linhas (hard = $hard) - fatie antes de seguir"
} elseif ($nLinhas -gt $soft) {
  Warn "diff com $nLinhas linhas (soft = $soft) - considere fatiar"
} else {
  Ok "diff com $nLinhas linhas (dentro do soft = $soft)"
}

# 5. travas de hash pendentes de verificacao
if (Test-Path $HashFile) {
  Warn "hashes travados em $HashFile pendentes - rode -CheckTests apos o implementer"
}

# ------------------------------------------------------------------- resultado
Write-Output ""
if ($script:violations.Count -gt 0) {
  Write-Output ("gate: FALHOU com " + $script:violations.Count + " violacao(oes)")
  exit 1
}
if ($script:warnings.Count -gt 0) {
  Write-Output ("gate: PASSA com " + $script:warnings.Count + " aviso(s)")
  exit 0
}
Write-Output "gate: PASSA"
exit 0

