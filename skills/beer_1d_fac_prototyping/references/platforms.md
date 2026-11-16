# Platforms: web, mobile, legacy

Read this before building a screen of a platform for the first time. Every screen, on every platform, is
anchored before it is built: the real page found in the target repo (file and commit), plus a reference image
of the existing state in `0_context/references/`. Web screens use the real components; mobile and legacy
screens are React rebuilds that can drift from the real app, so the code they rebuild is pinned and checked.

## Contents

1. Choose the platform per screen
2. Web: real components, `Reuse:`
3. Mobile and legacy: reference, kit, `Kit:`, `New candidate:`
4. Extending the kit by one component
5. Design tokens and fidelity per platform
6. Legacy pages

## 1. Choose the platform per screen

Every node of `sitemap.json` has `platform: web | mobile | legacy`; decide it per screen from the concept's
`Experience Per UI` and the layout decision. A flow may start on one platform and end on another: model the step
as an edge. The two sides share their fictional data in `shared/`. A legacy page is a `web` node for now
(section 6).

## 2. Web: real components, `Reuse:`

1. First find the real page: search `web-app` and `web-app-library` (read only) for the route, view or feature
   the screen shows, and record file and commit. Then scan the component inventory: `docs/components.md` and
   every `components/` folder under `src` (`src/components`, `src/layout/components`,
   `src/features/**/components`). Note UI library hints from its `package.json` (MUI 9 here). Build a short
   internal map: reuse candidates (name, path) and candidates for new pieces.
2. Import the real component through `@web-app/...` and feed it with MSW data. Do not mount providers or shells
   that trigger real authentication or writes beyond what the host's runtime stubs (Keycloak stub, MSW).
3. Label important elements in the review area with `Reuse: <Component>`. The handoff `Reuse` bullet carries
   the path and the commit, in the form of the example under section 3.
4. The screen file starts with the header comment (`source: web-app/<path>@<sha>` (or `web-app-library/...`), `covers:`, `deviation:`,
   `reference:`), the same keys as on mobile (section 3). `chain check proto` reports a screen without them
   (`ANCHOR-HEADER-MISSING`).
5. If the repo has no page or component for it, the header says `source: none (New candidate: <reason>)` and the screen is built in the
   look of the real app (its theme and components), not freely redesigned. If no component fits, mark
   `New candidate: <Name>` with the reason. In the hub, a web gap is not solved with
   one-off CSS in the screen. Check first whether an existing component covers it as a variant (size, tone,
   state). Otherwise ask the user to confirm the gap, build the smallest wrapper in the PROJ's `web/` folder,
   and list it under `New Component Candidates` so that `beer_architecture` and `beer_writing-plans` see it.

## 3. Mobile and legacy: reference, kit, `Kit:`, `New candidate:`

**Before building**, the images of the existing pages the PROJ changes or resembles (home, list, form and so
on) must exist; without them the build does not start. Ask the user for them, concretely, naming the screens you
expect to need from the concept and the layout decision. Image and code together are the reference, there is no
pixel comparison. Store the images in `<projects>/PROJ-<X>-<theme>/0_context/references/` (names that say the
screen, for example `mobile-home.png`).

**Read the code of the screens** that the images show:

- mobile: `app-worker` (React Native 0.86, Paper 5, React Navigation 7): `src/screens/<Name>/` (index, styles,
  components), `src/components/`, `src/features/`, `src/assets/fonts`, texts as i18n keys.
- legacy: `server-app` (Smarty or Twig templates and their controllers).

Compare image and code, and write down in the file header the code it rebuilds (`source: <repo>/<path>@<sha>`),
what the rebuild covers and leaves out (`covers:`, `deviation:`) and the images (`reference:`), as the existing kit
screens do.

**Look into the kit first**: `<projects>/app/kit/mobile/components` and its register (`app/kit/mobile/mobile-kit.md`,
one row per component with its `source:` lines). A component that exists is used as it is, and the screen labels
it `Kit: <Component>`. Build screens from kit components; do not write ad hoc styled `div`s that look like a
button, a card or a header.

**A component the kit does not have** is labelled `New candidate: <Name>` and handled one at a time (section 4).
Tell the user which components are missing before building them, so that the kit grows by decision and not by
accident: the mobile kit rebuilds only what a prototype needs (`app-worker` has hundreds of components).

Handoff and iteration log name both sides of the anchor. The `Reuse` section of the handoff has one bullet per
component (a `Reuse:` bullet cites `web-app`, a `Kit:` bullet cites `app-worker` or `server-app`):

```markdown
- Reuse: <Name> — `source: web-app/<path>@<sha>` — <intended use>
- Kit: <Name> — `source: app-worker/<path>@<sha>` — <intended use>
```

The iteration log's `Change` line names the reference image and the code files the screen was compared with.

## 4. Extending the kit by one component

One component per decision, never a batch. For each:

1. Confirm with the user that it is needed and that it is not a variant of an existing kit component.
2. Rebuild it in `<projects>/app/kit/mobile/components/` in React DOM from the template in `app-worker`, with the
   tokens of the kit (no MUI). The first lines of the file carry `// source: app-worker/<path>@<sha>` (one line
   per template; several templates, several lines) and, for components built against a reference image,
   `// reference: 0_context/references/<file>`. Export it from the kit's index.
3. Rebuild the register in `<projects>/app` with `npm run kit:register` (check: `npm run kit:register:check`).
   The text keys of new i18n strings are synced with `npm run sync:tokens` (read only on `app-worker`).
4. List it in the PROJ's handoff as `Kit:` once it exists. While it is only proposed, it stays `New candidate:`
   with its source reference.

A change to the kit touches every PROJ that uses it. Keep it small, additive, and check the drift report
(`npm run kit:drift` in `<projects>/app`, and the `DRIFT-KIT-COMPONENT` warnings of `chain check proto`): a
drifted component is re-synced by reading the template again and raising its sha, a deliberate act, not
a side effect. Legacy: `app/kit/legacy` stays empty and gets no new kit library from a PROJ (see section 6).

## 5. Design tokens and fidelity per platform

- **Web** follows the MUI theme of `web-app` (real components bring it). **Mobile follows the theme of
  `app-worker`** (colors, Lato fonts, metrics from the token sync), never the MUI theme.
- Fidelity modes of the original skill apply per PROJ, stated to the user before building:
  - **Design-system** is the normal mode here, because both platforms have a real design system.
  - **Hybrid**: design system where components exist, greyscale for documented gaps.
  - **Wireframe (greyscale)**: only when the layout decision or the user asks for it explicitly, for example when
    a UI/UX expert takes over the visual design later; keep the real components but do not add decoration.
  If `1c_design/design-language.md` or `design-delta.md` exists, read it; a local variation is recorded in the
  handoff under `Design Tokens And Styling`.
- The handoff states: `Use:` the platform tokens, `Avoid:` MUI inside mobile screens (and the reverse), and the
  line `Existing app components and design tokens take precedence over standalone mockup approximations: yes`.

## 6. Legacy pages

As long as the hub has no legacy view, a `server-app` page is a node with `platform: web`, built with the legacy
CSS mirrored into the screen's own scope (a wrapper class or CSS module in the PROJ's `web/` folder), not with
MUI and not as a new kit library in the hub. The header names the mirrored sources and their commit:
`source: server-app/<template>@<sha>` and `source: server-app/<stylesheet>@<sha>` (one line each), plus
`covers:`, `deviation:` and `reference:`. Once the hub has a legacy view, move such screens to `legacy/` and set
`platform: legacy` in `sitemap.json`; the header stays.
