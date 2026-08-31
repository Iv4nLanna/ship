# /ship

Pipeline de desenvolvimento para o Claude Code: leva uma feature ou um ticket
de bug até **commits atômicos locais + relatório**, através de fases com gate
verificável — teste vermelho provado por três checagens, golden master,
revisão adversarial consultiva. Nunca dá `push`, nunca abre PR. O PR é manual.

Agnóstico de stack: mede o repositório executando candidatos (`npm test`,
`dotnet test`, `pytest`, `go test`...), nunca deduz pela extensão do arquivo.
Quando o repositório não tem teste nenhum, o pipeline não finge — grava um
golden master e declara o teto do veredito por escrito.

## Instalar

```
/plugin marketplace add Iv4nLanna/ship
/plugin install ship
```

## Usar

```
/ship-init          uma vez por repositório — mede o que dá pra provar ali
/ship "objetivo"     todo dia — feature ou ticket de bug
```

`/ship` sem `.ai/pipeline.yml` no repositório para na primeira linha e manda
rodar `/ship-init` primeiro. Nunca improvisa comando.

## Estado

Validado ponta a ponta em repositório estático HTML/CSS (perfis alto e
baixo de capacidade de teste). `.NET` e outras stacks têm a escada de
capacidade escrita e ainda não exercitada por execução real — ver
`docs/superpowers/plans/2026-08-28-ship-pipeline.md`, Tasks 10-12.

Desenho completo e a evidência por trás de cada decisão:
`docs/superpowers/specs/2026-08-28-ship-pipeline-design.md`.

## Licença

MIT — ver `LICENSE`.
