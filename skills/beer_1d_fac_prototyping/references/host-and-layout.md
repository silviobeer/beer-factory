# Host app, folder layout and screen contract

Read this before building the first screen of a PROJ. Formats are fixed in the hub's conventions
(`<projects>/docs/conventions/`: `proj-layout.md`, `sitemap.md`, `prototype-files.md`); when this file and a
convention differ, the convention wins and the difference is worth a note to the user.

## Contents

1. Is this the right skill
2. Where the screens live
3. Settings and upstream checkouts
4. Starting and building the host app
5. The screen contract
6. The sitemap workflow
7. Several live candidates
8. Publish

## 1. Is this the right skill

`beer_fac-prototyping` is for a projects folder that holds the hub app: `<projects>/app/package.json` and
`<projects>/docs/conventions/` exist (the `factory-projects` repository). Anywhere else, stop and tell the
user to use `beer_prototyping`. If the folder has the hub app but the PROJ already has a `1d_prototypes/` written by
`beer_prototyping` (hand-written `sitemap.html`, no `sitemap.json`), do not mix the two: ask the user whether to
migrate that PROJ to the hub layout or keep it as it is.

## 2. Where the screens live

```text
<projects>/PROJ-<X>-<theme>/1d_prototypes/
  sitemap.json              source of truth for screens and flows
  sitemap.html              generated (chain proto sitemap), never edited
  implementation-handoff.md contract with the follow-up skills
  iteration-log.md          contract with beer_concept-sync
  web/                      web screens, real web-app components
  mobile/                   mobile screens, mobile kit in the phone frame
  legacy/                   only when a node has platform legacy
  shared/                   fictional data both sides use, no screens
  screenshots/              optional captures per screen and state
```

- Create `web/`, `mobile/`, `legacy/` only when a screen of that platform exists. A PROJ that uses more than
  one platform needs `shared/`; both sides read the same fictional data from it so that a flow reads
  consistently across devices. `shared/` has no framework imports.
- A node's `source` lies in the folder of its platform. Reference images for mobile and legacy go to
  `<projects>/PROJ-<X>-<theme>/0_context/references/`, never into `1d_prototypes/`.
- Screen sources stay in the PROJ folder. The host app mounts them; no development route, no entrypoint and no
  configuration in the product repositories (`web-app`, `app-worker`, `server-app`, `web-app-library` are read only).
- Mockups are disposable decision aids: no unit, component, e2e or snapshot tests for them. Verify in the
  browser.

## 3. Settings and upstream checkouts

The host app resolves four upstream checkouts: `web-app` (real components for web screens), `app-worker`
(template for the mobile kit, tokens, fonts), `server-app` (template for legacy pages) and `web-app-library`
(shared components such as modals). Order of
resolution: environment variable (`WEB_APP_DIR`, `APP_WORKER_DIR`, `SERVER_APP_DIR`, `WEB_APP_LIBRARY_DIR`), then the pin in
`<projects>/upstream.lock`, then the sibling checkout. The pins in `upstream.lock` are the commits the hub
builds against; only a deliberate script run moves them, never this skill.

The developer's factory settings carry the four checkout folders as `FACTORY_WEB_APP_DIR`,
`FACTORY_APP_WORKER_DIR`, `FACTORY_SERVER_APP_DIR` and `FACTORY_WEB_APP_LIBRARY_DIR`. `chain proto dev` and `chain proto build` pass them to
the host app. `chain check proto` takes each checkout from `WEB_APP_DIR`, `APP_WORKER_DIR`, `SERVER_APP_DIR` or `WEB_APP_LIBRARY_DIR`
when set and non-empty, else from the `path` of its entry in `upstream.lock` (relative to the lock's folder), so an
empty variable never silently disables the drift check. A comparison that cannot run is the error
`ANCHOR-UPSTREAM-MISSING` (or `ANCHOR-UPSTREAM-UNPINNED`), never a note. Exporting the variables is optional, e.g. to point at another checkout:

```bash
CHAIN=@SKILLS_HOME@/beer_chain/scripts/chain
export WEB_APP_DIR="${WEB_APP_DIR:-$(bash $CHAIN config FACTORY_WEB_APP_DIR)}"
export APP_WORKER_DIR="${APP_WORKER_DIR:-$(bash $CHAIN config FACTORY_APP_WORKER_DIR)}"
export SERVER_APP_DIR="${SERVER_APP_DIR:-$(bash $CHAIN config FACTORY_SERVER_APP_DIR)}"
export WEB_APP_LIBRARY_DIR="${WEB_APP_LIBRARY_DIR:-$(bash $CHAIN config FACTORY_WEB_APP_LIBRARY_DIR)}"
```

Run `chain check proto` without `--skip-drift` (an explicit structure-only mode: it skips the drift comparison, so it is never the final gate; the hub's own check has no such flag) and read its notes: the
line `drift check compared N of M source reference(s)` must show N = M; report it in the handoff prompt.

Read the upstream checkouts only. Never edit, check out or build in them. Record the commit you read from:
`git -C <checkout> rev-parse --short HEAD` is the `<sha>` of every `source:` reference (7 to 40 hex characters;
a source reference names the commit at which the template was read, not the pin).

## 4. Starting and building the host app

```bash
bash $CHAIN proto dev      # npm run dev in <projects>/app, http://127.0.0.1:5193 (fixed port)
bash $CHAIN proto build    # npm run build: path generation, typecheck, vite build
```

First use in a fresh checkout needs `npm install` in `<projects>/app` (the Font Awesome Pro access comes from
the developer's own npm configuration; never read, print or copy it). Reuse a dev server that already runs on
port 5193 and never stop one someone else started. A build that fails on a screen is a screen problem: fix the
screen, not the host.

Preview address of a PROJ: `/<PROJ-folder>/proto/<web|mobile|both>?web=<node-id>&mobile=<node-id>`. Deep links,
reload and the browser history work. The switch Web | Mobile | Both is the hub's; "Both" draws the browser
window and the phone frame side by side and labels the cross-platform edge between the two chosen screens.
Verify in a real browser, not by reading code: every screen, every declared state, every flow edge, a reload
on a deep link, and no console errors.

## 5. The screen contract

- File: `1d_prototypes/<web|mobile|legacy>/<Name>.tsx` with a default export taking `ProtoScreenProps`
  (`import type { ProtoScreenProps } from '@host/proto/types'`): `nodeId`, `platform`, `goto(nodeId, params?)`,
  `params`, `reportState(state)`. The host wraps each screen in `data-proto-id="<node id>"` and
  `data-proto-state="<state>"`; the screen reports its state through `reportState`.
- Important elements inside a screen (buttons, fields, rows, dialogs, panels, review labels) carry
  `data-proto-id="<node id>.<element>"`, kebab-case. Repeated elements take a stable key from the fixture data
  (`row-<id>`), never an index. Names do not change once the PROJ is pushed.
- Web screens import real components through `@web-app/...`. Data comes from MSW handlers in an optional
  `web/msw-handlers.ts` (named export `handlers`; the kit brings `ok`, `notFound`, `makeBootHandlers`). No real
  backend, no persistence, also none indirectly through an imported component or provider.
- Every screen file, on web, legacy and mobile, starts with the same header comment: `source:` lines
  (`<repo>/<path>@<sha>`, one per template or stylesheet, repo one of `web-app`, `app-worker`, `server-app`,
  `web-app-library`; `source: none (New candidate: <reason>)` instead when the repo has no such page), `covers:`,
  `deviation:` (what the replica leaves out) and `reference:` lines for the images it was compared with. `chain
  check proto` rejects a screen on any platform without them (`ANCHOR-HEADER-MISSING`) and drift-checks every
  `source:`. These are the hub's own rules (`docs/conventions/prototype-files.md` section 7, same `ANCHOR-*` codes).
- Mobile screens import from `@kit/mobile` (React DOM, no MUI, no React Native). The screen is drawn without a
  phone frame; the host adds it.
- The review area (separate from product copy) shows the labels `Reuse:`, `Kit:`, `New candidate:` with
  `data-proto-id="<node id>.review-<element>"`. Details: `platforms.md`.
- Show states where they exist: normal, empty, loading, error, success; add `offline`, `locked`, `dialog-open`
  and similar where the screen has them. Every declared state in `sitemap.json` must be reachable.
- Code minimalism: a few reusable primitives, small fixtures (two or three rows), shared compositions instead of
  copied shells. Ask whether the screen can be expressed with fewer pieces before writing it.

## 6. The sitemap workflow

`sitemap.json` is edited by this skill; `sitemap.html` is generated and the gate fails when it is stale.
After every change of `sitemap.json`:

```bash
bash $CHAIN proto sitemap <projects>/PROJ-<X>-<theme>
```

Format, ids, routes, edges and flows: `artifact-formats.md`. Ids: kebab-case, prefixed with the platform
(`web-orders-list`, `mobile-order-detail`). Hierarchy stays inside one platform; a step between platforms is an
edge (`web-order-dialog` to `mobile-order-detail`, label `synchronised`). Groups structure the tree and are not
built. Do not add nodes for sibling PROJs.

## 7. Several live candidates

When the concept lists `Candidate Directions` or `layout-decision.md` lists `## Carried Forward`, the hub layout
puts each live candidate in its own `1d_prototypes/<candidate-slug>/` folder with its own `web/`, `mobile/`,
`shared/` and `iteration-log.md`, and defers `sitemap.json` and the handoff until one candidate remains (a
top-level `sitemap.json` would move the PROJ to the stage `prototype`). The host app discovers screens only
below the top-level `web`, `mobile` and `legacy` folders next to a top-level `sitemap.json`, so it cannot serve
candidate folders yet. Therefore tell the user before building: the candidates can be compared on the
wireframes of `layout-exploration.html`, or the PROJ can decide on one candidate first. Do not invent a
workaround; when the user wants candidate screens anyway, build them in the candidate folders, review them from
the files, and record that the hub cannot preview them. When the user drops one: remove it from
`Carried Forward`, move its folder to `1d_prototypes/_dropped/<candidate-slug>/`, append it to
`1_concept/PROJ-<X>-direction-log.md` (format in `beer_concept`) and never read `_dropped/` again. When one remains,
move its files up to the layout in section 2, move its log to `1d_prototypes/iteration-log.md`, replace
`Carried Forward` by `Selected Direction` in `layout-decision.md` with the deciding reason in `## Finding`, and
write the sitemap and the handoff.

## 8. Publish

Publishing the hub is a static build of the whole `factory-projects` repository (phase 7 of the hub plan): a
push to `main` produces the artefact, branches get a preview. There is no `chain` verb for it and this skill
does not publish. After approval, tell the user that committing and pushing the PROJ folder is what makes the
prototype appear in the hub. Prototype content (fictional data, fixtures) must therefore be safe to publish: no
customer data, no secrets, no tokens, no internal URLs with credentials.
