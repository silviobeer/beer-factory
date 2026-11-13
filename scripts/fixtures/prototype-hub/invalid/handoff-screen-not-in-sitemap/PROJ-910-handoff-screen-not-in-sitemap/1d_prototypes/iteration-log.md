# Mockup Iteration Log — PROJ-910 handoff-screen-not-in-sitemap

## Iteration 1 — 2026-11-05
- Question: Does the order dialog fit over the list without hiding it?
- Finding: Yes, the list stays visible behind the dialog at desktop width.
- Change: First build: list, dialog (normal, error, success), device list and detail.
- Driver: own decision
- Affects concept: no (presentation-only)
- Screen(s): `web/OrdersList.tsx`, `web/OrderDialog.tsx`
