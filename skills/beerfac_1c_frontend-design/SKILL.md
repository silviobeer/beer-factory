---
name: beerfac_frontend-design
description: "Define a design language, component catalog and showcase when wireframing reveals a missing or incomplete design system."
---

# Define the design system

After wireframing, agree on a visual direction and document it in `1c_design/design-language.md`. Deliver reusable design rules and a working showcase before prototyping. For one missing component during prototyping or development, go directly to [Extending The Design System](#extending-the-design-system).

**Projects folder.** Run `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` to locate `<projects>` (`FACTORY_PROJECTS_DIR`, otherwise `specs/` in the current repo). Project paths below are relative to `<projects>/PROJ-<X>-<theme>/`. Confirm the exact project if unclear. Below, `factory` means `bash @SKILLS_HOME@/beerfac_factory/scripts/factory`.

Write documentation in English. Limit code to theme configuration, components, the playground and the showcase. Exclude feature screens, business logic and data fetching.

## 1. Check the decision and scope

Read `1b_visual-companion/layout-decision.md` for Project Mode, Design System State, Shape Brief, containers and selected or remaining layouts. Check the audience and preferences in `docs/PRODUCT.md` if present and the **Problem And Goal** and **Primary Users And Scenarios** sections of `1_concept/PROJ-<X>-concept.md`. If the layout decision is missing or contradictory, resolve it with the wireframing owner before designing.

| Evidence | Action |
|---|---|
| Established system, accepted library defaults or explicit skip | Hand off to prototyping with the existing reference or the agreed greyscale fallback. |
| Hybrid with documented gaps | Preserve existing tokens and components. Agree only on the missing rules and pieces. |
| Greenfield without a system and approval to define one | Compare directions in step 2. |
| Existing approved direction | Resume at the first missing deliverable. Reopen decisions only if the user requests changes or new constraints conflict. |

For tightly linked UI projects, use one canonical design language in the first approved UI project. List all consumers under `## Applies To`. Share brand, audience, shell, tokens, typography, status colors, component styling and accessibility rules. Record only justified workflow, role or risk differences in the sibling’s `1c_design/design-delta.md`. Pass both paths through wireframes, prototypes, PRDs, architecture and plans.

### Divide the work

<!-- only:claude -->
- When Claude `Agent` subagents are available, all design documentation, showcase, and component edits are worker-owned; dispatch each with narrow, explicit file ownership.
<!-- /only -->
<!-- only:codex -->
- When Codex subagents are available, all design documentation, showcase, and component edits are worker-owned; use `spawn_agent` with narrow, explicit file ownership.
<!-- /only -->
<!-- only:antigravity -->
- When Antigravity subagents are available, all design documentation, showcase, and component edits are worker-owned; start each with `invoke_subagent` (`TypeName: "self"`, `Workspace: "inherit"`) and narrow, explicit file ownership.
<!-- /only -->
- The lead owns decomposition, dispatch, integration, deterministic verification, gates, and operational records.
- Dispatch independent tasks with disjoint ownership concurrently. Serialize dependencies and overlapping files.
<!-- only:claude -->
- Delegate integration corrections as `Agent` follow-up fix tasks; the lead must not patch covered edits directly.
<!-- /only -->
<!-- only:codex -->
- Delegate integration corrections with `followup_task`; the lead must not patch covered edits directly.
<!-- /only -->
<!-- only:antigravity -->
- Delegate integration corrections to the existing subagent with `send_message` (or a follow-up `invoke_subagent` with `TypeName: "self"`); the lead must not patch covered edits directly.
<!-- /only -->
- Edit locally only when subagents are unavailable or delegation is prohibited, and report that reason explicitly.

## 2. Agree on a direction

For a new system, ask **“What mood should the interface evoke?”** before proposing colors, fonts or controls. Wait for the reply, then ask for optional inspirations. Extract constraints from them without cloning examples. Confirm only missing audience details and supported modes.

Read `docs/ARCHITECTURE.md` § Stack for the framework, styling and library. For a legacy app without that section, check `package.json`, confirm unknowns and record the stack there. Reference the section from the design language. In code-free discovery, record any known constraints and leave undecided technology open.

For a new system, compare two or three distinct, accessible directions. Show how primary colors, surfaces, contrast, status accents, display/body fonts, control shape, emphasis, fill, focus and density support the mood. Explain trade-offs. For hybrid work, limit the comparison to documented gaps.

Use the [playground instructions](references/catalog.md#decision-playground) to let the user try the alternatives. Verify the controls before presenting them. **Wait for explicit selection of a direction or named combination** before changing production tokens or components.

## 3. Record the design and build the catalog

Use the [artifact templates and showcase contract](references/catalog.md). Record the approved mood, inspirations, chosen settings, rejected alternatives and rationale. Define semantic colors for text, surfaces, actions and status in each supported mode. Specify type roles and scale, spacing, content width, padding, radius, shadows, effects, distinctive details and pitfalls.

Start a new system with color and type tokens, a `Button` and a labeled `Field` or `Input` with help, focus, disabled and error states. Add only pieces required by planned screens. Prefer an existing variant, then a themed library control, then a custom implementation. Define purpose, variants, sizes, states and tokens for each piece.

| Destination | What to deliver |
|---|---|
| Both tracks | Project rationale in `1c_design/design-language.md`. Keep standing rules and patterns in `docs/DESIGN-SYSTEM.md`, without an inventory. |
| Application available | Implement components with export doc blocks. Build `/dev/components` and generate `docs/components.md` and colocated `components.registry.json` with `factory render registry --json`. Never edit generated files by hand. |
| No scaffold | Build `1c_design/component-showcase.html` with matching anchors and clearly labeled planned imports. Defer production components and registry generation until an application exists. |

## 4. Verify and hand off

- Open the showcase. Inspect each component, state and variant in every supported mode. Check the minimum controls for new systems, text contrast, keyboard focus and a matching `#pattern-<name>` section for each documented pattern.
- In an app, verify loaded fonts, CSS variables and library theme inheritance. Run `factory render registry --check`. For nested apps use `factory render registry <app> --out docs/components.md` with `--json` for initial generation or `--check` for verification.
- Run `factory check caps` or count lines manually in discovery. Keep `docs/DESIGN-SYSTEM.md` within 80 lines. Move examples to the showcase.
- Report paths, verified modes and check results. Finish required reviews here. For a failed or unavailable check, name the blocker and owner and stop. Obtain user approval before handoff. Where Git is available, commit project artifacts separately from code using `git -C <projects> …`.

Give a copyable prompt for a new user-started session. Replace placeholders with actual paths, selected direction and outstanding decisions. Never start the next producing skill, use `/compact` or skip directly to requirements.

> Run beerfac_prototyping PROJ-<X>-<theme> in <workspace>. Use <layout decision>, <design language and applicable delta or fallback>, and <showcase if available>. Preserve <constraints and open choices>.

## Extending The Design System

When `beerfac_prototyping` identifies a `New candidate:` or `beerfac_4-dev` needs a missing piece, apply this procedure within that task.

1. Check the registry or standalone showcase for an existing component. Prefer a variant. Obtain user confirmation before adding a genuinely new component.
2. Define the anatomy, variants, states and tokens for this piece only. Update the showcase at `#<kebab-name>`. In an app, add the export doc block and regenerate the registry.
3. Change the design rules only when a rule changes. Add a corresponding `#pattern-<name>` section for every new pattern.
4. Repeat the applicable checks in step 4 before using the piece. Return the verified anchor to the caller.
