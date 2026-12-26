# Design artifacts and showcase

## Decision playground

When an app scaffold exists, put it at `/dev/design-lab`, outside production navigation, with no authentication, data fetching, or persistence. Before scaffold, write `<projects>/PROJ-<X>-<theme>/1c_design/design-playground.html` as self-contained HTML, CSS, and minimal client-side JavaScript. It must remain available until the design language is approved; it may then stay as the rationale/prototype or be replaced by the route, but it must never become a second source of production tokens.

Use two or three representative page types from the layouts, or fewer if the product has fewer. Show realistic content and a form with labels, help, focus, error, disabled, primary and secondary states.

Switch between directions and expose the current font pairing, radius, density, spacing, supported modes and control states. Keep experiments local to the page. Verify every switch, page link and reset without mutating production tokens.

## Design language

Use only supported modes. For hybrid work record inherited decisions and gaps. Omit playground fields for an existing system without a new comparison.

**`<projects>/PROJ-<X>-<theme>/1c_design/design-language.md`** — The design language document:

```markdown
# Design Language — [Project Name]

> [One sentence: the visual personality]

## Applies To
- PROJ-<X>-<theme>: canonical owner
- PROJ-<Y>-<sibling>: consumes this design language

## Tone
[Professional/Playful/Minimal/Bold/etc. — with reasoning]

## Mood & Inspiration
- Mood: [user-approved mood]
- Inspirations: [links/descriptions, or "none supplied"]

## Minimum Set Decision
- Selected direction: [name and short rationale]
- Alternatives considered: [names and why not selected]
- Button and form treatment: [approved direction]
- Font pairing: [approved direction]
- Decision playground: [path or route, and the selected playground settings]

## Color Palette

### Light Mode
| Token | Value | Usage |
|-------|-------|-------|
| --primary | #... | Main actions, links |
| --secondary | #... | Secondary actions |
| --accent | #... | Highlights, badges |
| --background | #... | Page background |
| --surface | #... | Cards, panels |
| --text-primary | #... | Headings, body |
| --text-muted | #... | Secondary text |

### Dark Mode
[Same table with dark variants]

## Typography
| Role | Font | Weight | Usage |
|------|------|--------|-------|
| Display | [font] | 700 | Page headings, hero |
| Body | [font] | 400/500 | Paragraphs, UI text |
| Mono | [font] | 400 | Code blocks, data |

## Spacing
- Base unit: [4px/8px]
- Section padding: [py-16/py-24]
- Card padding: [p-4/p-6]
- Content max-width: [max-w-6xl]

## Border Radius
- Buttons: [rounded-md]
- Cards: [rounded-lg]
- Badges: [rounded-full]

## Shadows
[Scale definition]

## The One Thing
[What makes this design memorable and distinctive]

## Anti-Patterns
- [What NOT to do in this design]
```

Include a short implementation-facing section:

```markdown
## Implementation Notes
- Project mode: greenfield | hybrid
- UI stack: <framework + component library>
- Existing tokens/components to preserve:
- New tokens/components allowed:
- Existing app design takes precedence over exact mockup CSS: yes/no
```

## Application theme and components

Skip this section without a scaffold.

**Theme configuration** — write the tokens into whatever the chosen stack themes with: the styling config named in `docs/ARCHITECTURE.md` § Stack (a Tailwind config, a UnoCSS preset, a theme file) plus the global stylesheet holding the CSS custom properties. Extend the existing config, never overwrite it, and make sure the component library picks the variables up.

**The components themselves** — implement each catalog entry in the chosen stack, in the project's component directory (for example `src/components/ui/`). Tokens only: no hardcoded hex values, no arbitrary pixel sizes. Every component must be usable without further styling by the consumer.

## Standing rules

**`docs/DESIGN-SYSTEM.md`** — the curated baseline slot the factory already reserves for the design system (`beerfac_intake` and `beerfac_bootstrap` list it and point at this skill when no design system exists). It is compiled into every `frontend-implementer` and full-stack `implementer` worker file, so it is **capped at 80 lines** (`factory check caps`) and holds rules only — no component inventory, no rationale:

```markdown
# Design System — [Project Name]

Stack: [framework + component library] · Showcase: `/dev/components`
Inventory: `docs/components.md` · Rationale: `<projects>/PROJ-<X>-<theme>/1c_design/design-language.md`

## Tokens
| Purpose | Class | Never |
|---------|-------|-------|
| Page background | `bg-background` | `bg-white`, hex values |
| Primary action | `bg-primary text-primary-foreground` | own colors |
| Muted text | `text-muted-foreground` | `text-gray-500` |

## Scales
- Type: `text-xs sm base lg xl 2xl 3xl` — nothing in between, no `text-[17px]`
- Spacing: 4-step scale · card `p-6` · section `py-12` · stack gap `gap-4`
- Radius: button `rounded-md` · card `rounded-lg` · badge `rounded-full`
- Shadow: `shadow-sm` (card) · `shadow-lg` (overlay) — no others

## Patterns
| Pattern | Rule |
|---------|------|
| Page shell | `AppShell > PageHeader > content` — never a custom layout |
| Form | Label above field, error below, submit bottom-right |
| Empty/Loading/Error | Every data view has all three — use the catalog's state components |

## Do / Don't
- Do: compose from registered components (`docs/components.md`)
- Do: use the named token classes for colors and sizes
- Do: extend the registry through the design-system procedure

## Extending
Variant before new component. Procedure: `beerfac_frontend-design` → Extending The Design System.
```

Every Don’t rule must pass the trap test (include pitfalls that are likely, expensive or invisible to QA, with an alternative and reason).
Keep target-state Dos here; project-specific Don’ts that pass the test belong in
`docs/GUIDELINES.md` § Traps with alternative and reason, without repeating generic
role rules. Artifact-style Don’ts belong in `docs/review-checklist.md` § Antipatterns
with detection signal and severity. Showcase `Don’t:` examples stay as visual traps.

Write tokens as **classes, not hex palettes** — the implementer needs what to type. The hex values live in the design language document and in the CSS variables.

## Generated registry (application only)

**`docs/components.md`** — the component registry. **Do not write it by hand.** Each component carries its own metadata in a doc block above the export, and `factory render registry` collects them from every outermost `components/` folder under `src/` (`src/components`, `src/layout/components`, `src/features/**/components`, …; a nested app root writes the repo-root registry with `<app> --out docs/components.md`):

```tsx
/** Actions. Not for navigation — use Link.
 *  @variants primary|secondary|ghost|destructive  @sizes sm|md|lg
 *  @states hover|focus|disabled|loading */
export function Button(props) { … }
```

Write the doc block while you write the component, then run `bash @SKILLS_HOME@/beerfac_factory/scripts/factory render registry` (nested app root: `<app> --out docs/components.md`). The purpose line and the "not for" hint are the only parts no parser can derive — they belong next to the code, not in a second list. From here on the registry stays current the same way: implementers (P5) write doc blocks, the wave gate verifies with `--check`, P7 curates the prose, never the table.

The showcase route reads the same entries instead of copying them: once `/dev/components` exists, run the first generation with `--json` (`factory render registry --json`, nested app root: `<app> --out docs/components.md --json`). It also writes `components.registry.json` next to the route — one object per component name with `import`, `purpose`, `variants`, `sizes`, `states`. From then on the file itself is the opt-in: every run rewrites it, `--check` fails when it is stale, and a component name used twice fails, since the JSON (like the anchor) is keyed by name. A project without the file behaves exactly as before.

## Showcase page

Render every component with all variants, sizes and states in each supported mode.

Where it lives:

- **App scaffold exists** → the route `/dev/components` (the path `beerfac_4-dev` visits). Out of production navigation, no auth, no data fetching — it must render without a backend, or it is worthless in the P6 audit.
- **No scaffold yet** (discovery track, pre-scaffold greenfield) → `<projects>/PROJ-<X>-<theme>/1c_design/component-showcase.html`, plain HTML+CSS with the components rebuilt by hand. **Same structure, same anchors** — P5 ports it to the route with the first UI story, and porting is then mechanical: keep the sections, replace each rebuild with the real import and each copied purpose line with the JSON lookup (generate it once with `--json`). Only the import line differs: it names the planned path, `→ @/components/ui/button (after scaffold)`.

Structure — three sections, in this order:

1. **`#tokens` — Foundations.** `#colors` (swatch grid: token · class · hex, supported modes **side by side** — contrast breaks are only visible in comparison), `#typography` (every step rendered at size with its class next to it), `#spacing`, `#radius`, `#shadow`.
2. **Components.** One section per registry entry, in **registry order (alphabetical)**, so a missing component is a visual diff and not a search. Each section carries: the purpose line, imported from `components.registry.json` (the route) or written inline for the planned component (standalone HTML) — a hand-copied purpose on the route drifts from its doc block · the import line · one row per variant · one row per size · one row per state (incl. disabled, loading, error) · a `Don't:` example only where a real trap exists.
3. **Patterns.** One section per entry under `## Patterns` in `docs/DESIGN-SYSTEM.md` — no more, no less, so the list stays self-limiting. Anchors `#pattern-<name>`. A one-line rule ("label above field, error below, submit bottom-right") does not produce identical screens; the rendered composition does. This is what stops `beerfac_prototyping` and P5 from inventing their own form layout per screen.

**Anchors are the contract:** `id` = kebab-case of the registry name (`BulkBar` → `#bulk-bar`; patterns `#pattern-form`). Mockups, PRDs, and wave plans link straight to `/dev/components#bulk-bar`, so the registry needs no link column. `factory render registry --check` fails when a registered component has no section on the page — the showcase is the only one of the three artifacts that could otherwise rot in silence.

A sticky header carries: project · stack · links to the design rules and available inventory · a mode toggle when both modes are supported.

The component showcase remains static — no props playground. Interactive experimentation belongs only in the separate decision playground, which exists to make a design choice before the system is sealed.
