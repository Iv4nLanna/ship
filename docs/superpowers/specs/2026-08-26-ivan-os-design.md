# IVAN.OS — Design Doc

**Data**: 2026-08-26
**Status**: Aprovado (pendente revisão da spec)
**Autor**: Ivan Lana + pipeline GLM (brainstorm dirigido)

---

## 1. Conceito

> **Tese**: "Meu GitHub é um sistema operacional — ligue o monitor e explore."

Portfólio pessoal de Ivan Lana (dev intermediário, foco em crescer) apresentado como
um sistema operacional fictício estilo terminal/CRT hacker. Navegar o portfólio =
usar o OS. As credenciais reais do autor (Rinha de Backend ×2, projeto criativo
a-corte, humor "parada daora") são o conteúdo e a voz.

### Nome

`IVAN.OS v0.4.1` — a versão do OS acompanha os anos de carreira do autor (piada sutil).

### Referência de gênero

Sites-"OS" autoriais (ex.: robertoizquierdo.com/RI-OS), mas com sabor próprio:
terminal/CRT fósforo verde, não desktop-pixel nem clean-moderno.

## 2. Identidade Visual

| Elemento | Decisão |
|---|---|
| Paleta primária | Verde fósforo `#33FF66` |
| Paleta secundária | Âmbar `#FFB000` (warnings/highlights) |
| Fundo | Preto profundo `#0A0E0A` |
| Tipografia | JetBrains Mono (+ fallback monospace) |
| Títulos | ASCII-art gerados no boot |
| Textura CRT | Scanlines + flicker ~2% + vignette curva (overlay CSS) |
| Som | Beeps WebAudio sintetizados (zero assets). Começa MUTADO; destrava na 1ª interação do usuário (política de autoplay); toggle visível na topbar com estado persistido em localStorage |

### Leis do sistema (invioláveis)

1. **Keyboard-first**: tudo operável sem mouse
2. **Conteúdo real selecionável/copiável**
3. **Sem scroll infinito**: navegação espacial entre janelas
4. **Piadas só no shell, nunca no conteúdo sério**

## 3. Experiência

### Boot Sequence (~4s, ESC pula)

Sequência BIOS fictícia: mem check, loading repositories 16/16, mounting
/dev/experiencia, rinha-daemons (2 championships found). Final: avatar pixelado
digita `login: ivan`. Segunda visita: boot rápido 1s (localStorage).

### Desktop

- **Wallpaper**: shader Canvas leve — grid respirando + cruft
- **Topbar tmux-style**: sessão, relógio real, uptime da visita
- **Dock inferior**: apps como ícones ASCII `[▤]`

### Apps (janelas)

| App | Conteúdo | Notas |
|---|---|---|
| `about.txt` | Bio em tom README, links LinkedIn/GitHub copiáveis (1 tecla) | Primeira janela aberta |
| `projects/` | File manager dos 16 repos; abrir = janela detalhe com stats | Cada repo com imagem própria (ver §4) |
| `rinha.app` | Placar de campeonato: participações, desafios, gráfico ASCII animado de throughput | App-coringa: credencial vira atração |
| `skills.sys` | Monitor de processos: skill = processo (%CPU = nível, RAM = anos) | Go/C#/Python/etc em tempo real fake |
| `contact.sh` | Formulário estilizado terminal com mailto real | Validação com mensagens tipo terminal |

### Interações-âncora

- `Ctrl+K`: command palette (`run: rinha`, `open: projects`)
- Janelas: drag, foco/z-index, `⌘W` fechar, `⌘M` minimizar ao dock
- Easter egg MVP: apenas `sudo hire-me` no desktop (outros ficam pro slice de polimento)

## 4. Imagens por projeto

Cada repo tem thumbnail própria na janela `projects/`. Estratégia por tipo:

| Estratégia | Projetos |
|---|---|
| Screenshot real (o projeto tem UI) | a-corte, FPS-JS, Design-UX-LABS, portifólio antigo |
| Gerada IA (GLM-Image, conceito na paleta) | rinha ×2 (arena cibernética), chatbot Go (nuvem ASCII), CS2-PREDICTOR (scope+gráfico), ATS-adapter, Palo-Analyzer, Pipeline-QuantDev |
| ASCII-art dedicado (tipográfico) | caça-ao-tesouro, gerenciador-tarefas, profile |

**Tratamento unificado**: duotone verde/âmbar + scanlines leves + moldura CRT.
Set completo gerado/aprovado em batch ANTES da integração (gate humano).

## 5. Arquitetura Técnica

Abordagem **híbrida por camadas**: drama visual onde importa, DOM nítido onde o
conteúdo vive.

| Camada | Tecnologia | Razão |
|---|---|---|
| Base | Vite + React 18 + TypeScript | SPA estática p/ GitHub Pages; sem Next (rotas desnecessárias) |
| Estado OS | Zustand | Store única: windows[], zIndex, focusedId, bootState, sound |
| Boot/Wallpaper | Canvas 2D + shader CSS vars | Drama sem peso de Three.js |
| Window Manager | Componentes próprios (~150 linhas) | Nenhuma lib WM boa p/ React existe |
| Animações | Framer Motion | Springs físicos nas janelas |
| Áudio | WebAudio API | Beeps sintetizados, zero assets |
| Ícones | ASCII/SVG próprios | Consistência |

### Estrutura (vertical slices)

```
src/
├── os/            # kernel: store, WindowManager, boot, sound
├── apps/
│   ├── about/
│   ├── projects/    # index.tsx + register.ts + imgs/
│   ├── rinha/
│   ├── skills/
│   └── contact/
└── crt/           # overlays visuais compartilhados
```

Apps auto-registrantes via registry; zero acoplamento entre slices.

### Dados

- `content.ts` tipado único: `Project { name, lang, desc, img, url }`
- Imagens em `/public/projects/`

### Deploy

GitHub Pages via GitHub Actions → `iv4nlanna.github.io/portfolio-os/`.
Hash interno para navegação (sem rotas de URL).

### Guard-rails de performance

- Boot < 60ms/frame; wallpaper pausa com aba oculta
- Lazy-render: janela monta só no primeiro open
- Lighthouse ≥90 alvo

## 6. Pipeline de Agentes (produção)

Harnesh: OpenCode. Modelo por papel.

| Agente | Modelo | Papel |
|---|---|---|
| @director | glm-5.3 | Specs por slice, revisão semântica, deriva |
| @builder | glm-5.3-flash | Constrói slice conforme spec; build/tests local |
| @judge | glm-5.3-flash | Sensory-only: screenshots Playwright, vídeo das animações, veredito objetivo |
| @auditor | glm-5.3-flash | Lighthouse, axe-core, console-errors, E2E teclado |

Humano = gate entre milestones. Nada mergeia sem aprovação.

### Loop visual

```
builder termina slice
→ judge: screenshot multi-viewport + vídeo (boot/animações)
→ compara vs design-system.md + critérios do slice (máx 3 iterações)
→ aprovado → humano revisa → merge
```

### Critérios verificáveis

- Paleta: cores dominantes do screenshot vs tokens
- Boot: vídeo <4s completo, ESC funciona, zero frames congelados
- Janelas: script Playwright open/close/drag/minimize + screenshot cada estado
- Contraste: axe numérico WCAG AA
- Perf: Lighthouse ≥90, console limpo
- Teclado: E2E navegação completa Tab/arrows/Ctrl+K

### Ordem de construção

1. kernel + boot
2. about.txt
3. projects/ (+ imagens batch)
4. rinha.app
5. skills.sys
6. contact.sh
7. polimento CRT global + mobile fallback + easter eggs extras

## 7. Riscos e Mitigações

| Risco | Mitigação |
|---|---|
| CRT cansa vista | Flicker ~2% + toggle intensidade + prefers-reduced-motion auto-off |
| Mobile hostil a OS | Fallback "mobile OS": janelas fullscreen empilhadas, dock→tab bar |
| Scope creep piadas | Easter eggs só em slice próprio pós-MVP |
| Boot chato recorrente | localStorage → boot 1s na 2ª visita |
| SPA routing em Pages | Sem rotas URL (hash interno) — eliminado por design |
| Imagens IA ruins em batch | Gate humano aprovando set antes da integração |

## 8. Decisões assumidas

1. pt-BR primeiro; i18n EN pós-MVP
2. 100% estático: sem backend/login/analytics
3. Repo novo: `portfolio-os` (destino do repo atual `portif-lio` a decidir pelo dono)
4. Som mutado até 1ª interação (política de autoplay dos browsers), toggle na topbar persistido em localStorage

## 9. Definition of Done

> Recrutador abre o link em desktop e mobile; assiste boot ≤4s (ou 1s, visitante
> recorrente); navega os 5 apps por teclado OU mouse; vê projetos com imagens
> coerentes; copia email; console limpo. E pensa: "esse cara faz parada daora."
