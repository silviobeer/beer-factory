# Preview and reuse

## Execution Modes

Choose and announce the execution mode separately from visual fidelity:

- **Components (default with a usable app runtime):** Keep mockup screens, fixtures, and simulated interactions in `<projects>/PROJ-<X>-<theme>/1d_prototypes/`, using the existing stack's source format (not necessarily React). Import real components and their styles/tokens. Reuse required UI providers, but do not mount providers or shells that trigger real authentication, data fetching, or writes; use existing presentation components and fixture seams instead.
- **Standalone HTML (without a usable app runtime):** One self-contained HTML file per screen, inline CSS and small vanilla JavaScript, no external dependencies or build step. Reproduce documented visual patterns and label intended component reuse. This includes discovery with screenshots/design references but no source code.

Inspect the existing start commands, routing, preview setup, imports, and provider requirements before choosing. Use an existing dev preview or Storybook when suitable; do not introduce Storybook. Reuse a running project dev server when available, otherwise start it with the existing project command and confirm the actual local URL. Never stop or replace a server owned by someone else.

Keep only framework-required development entrypoints and minimal integration configuration outside the PROJ folder. For example, a development route at `/dev/mockups/proj-42` can import a screen from `1d_prototypes/`. Use the framework's development-only mechanism and verify the mockup entry is inaccessible in production; hiding a navigation link is insufficient. Check imports, styles, and refresh/deep links through the real preview. If the toolchain excludes the PROJ folder, first try the smallest supported source/include or filesystem-access configuration change. If importing from that location still requires a second runtime or broad refactor, keep the sources in the PROJ folder and use the documented HTML fallback below; do not relocate them into production source directories.

Do not scaffold a second app or broadly refactor production components to make a mockup work. Diagnose startup failures and make bounded fixes within the existing preview setup. If no usable runtime remains, or component isolation/source placement requires a broad refactor, announce standalone HTML fallback and record the specific blocker, attempted remedy, and approximated components in the handoff. The fallback permits mockup review and subsequent requirements work, but does not count as a verified component preview. Existing HTML mockups need no automatic conversion.

## Fidelity Modes

Pick the fidelity from the project mode and design references. State the chosen mode to the user before building.

- **Wireframe (greyscale):** Default for greenfield projects with no design system, especially when a UI/UX expert takes over the visual design later. Use a neutral greyscale palette, very small border radii (about 2–4px), no brand colors, no decorative imagery. Communicate structure, hierarchy, flows, and states — not visual identity. This keeps mockups cheap to change during iteration and avoids implying final styling.
- **Design-system:** Use when an existing design system is present (brownfield) or when `beerfac_frontend-design` produced a `design-language.md`. Adopt the existing or defined tokens, colors, typography, spacing, and radii so the mockups read as the real product.
- **Hybrid:** Apply the existing design system to known areas and fall back to greyscale wireframe for the documented gaps.

If `beerfac_frontend-design` was skipped and no existing component styling or design reference establishes a visual identity, default to **Wireframe (greyscale)**. In a greenfield scaffold with styled real components, preserve those components and select **Design-system** fidelity (or **Hybrid** for gaps); do not recolor them solely to force wireframe fidelity. With unstyled primitives, component execution and greyscale wireframe fidelity can coexist.

## Match the product

Load design references:

- Use the agreed design language for this project.
- If the concept or layout decision names a canonical sibling design language, use that file and apply only local `design-delta.md` differences.
- Check `docs/DESIGN-SYSTEM.md` (the curated design system baseline). If present, reuse its tokens, scales, patterns, and do/don't rules, and read `docs/components.md` for the component inventory.
- For composed layouts — form, empty/loading/error state, page shell — open the documented showcase (for example `/dev/components#pattern-<name>`, or `1c_design/component-showcase.html` before the scaffold) and reuse the actual pattern in component mode, or reproduce it in standalone HTML mode. Do not invent a layout that a pattern already fixes; that is how two screens end up with two different forms.
- If the project keeps page templates or starter screens, start a matching screen from a copy in `1d_prototypes/` and build only the difference to the concept; never edit the template itself (a change every screen needs is its own design-system change). Label it `Reuse: <Template>` and name it to the user before building.

If no design reference exists, scan:

- `tailwind.config.*`
- CSS custom properties such as `--color-*` and `--font-*`
- `globals.css` or `theme.css`
- Existing HTML/CSS files

On the **discovery track there is no codebase to scan**. Use `0_context/existing-state.md` and the screenshots/links in `0_context/references/` as the design source instead: derive colors, typography, spacing, radii, and component patterns from the captured design system. This is the design-system fidelity input when there are no config files.

If style evidence exists (config, design language, or captured existing state), reuse it in **design-system mode**. Otherwise, for greenfield discovery, use **Wireframe (greyscale)** rather than inventing a visual identity.

Detect existing components before building mockups:

- `docs/components.md`
- every `components/` folder under `src/` (`src/components/**`, `src/layout/components/**`, `src/features/**/components/**`)
- UI library hints in `package.json` such as shadcn, Radix, MUI, Chakra, or Headless UI
- Existing dialog, modal, drawer, table, form, button, card, badge, tabs, and command components

Keep a short internal component map:

```markdown
Reuse candidates:
- Button: `src/components/ui/button.tsx`
- Dialog: `src/components/ui/dialog.tsx`
- DataTable: `src/components/data-table.tsx`

New component candidates:
- BulkActionBar — no matching batch-action component found
```

In a separate review area, label important mockup elements:

| Screen element | Review annotation |
|----------------|-------------------|
| Save action | `Reuse: Button` |
| Delete confirmation | `Reuse: Dialog` |
| Orders table | `Reuse: DataTable` |
| Batch actions | `New candidate: BulkActionBar` |

Do not silently invent UI pieces. If no existing component fits, mark `New candidate:` and briefly explain why.

## Shell

Detect the app shell:

- Header/topbar: position, height, background color, breadcrumb structure
- Sidebar: width, color, navigation items, active state
- Main content area: padding, scrolling, max width

If an app shell exists, use its presentation layout for every applicable mockup (real imports in component mode, a static approximation in HTML mode). If no shell exists, for example a landing or login page, mock up the screen without a shell.

## Standalone HTML

- Use a few reusable primitives such as `.shell`, `.panel`, `.toolbar`, `.button`, `.table`, `.state`, and `.overlay`.
- Use `data-*` attributes for interactions, for example `data-open="trend-panel"`.
- Use one central JS handler for common actions: open/close overlay, switch tab, next/previous step, select row.
- Avoid duplicated markup. If screens share a structure, reuse it with different labels and placeholders.
- Keep sample data small: two or three rows/cards are enough.
- Avoid long resets or utility-class lists.
