# Mockup Iteration Log — PROJ-903 demo-full

## Iteration 1 — 2026-11-05
- Question: Does the order dialog fit over the list without hiding it?
- Finding: Yes, the list stays visible behind the dialog at desktop width.
- Change: First build: list, dialog (normal, error, success), device list and detail.
- Driver: own decision
- Affects concept: no (presentation-only)
- Screen(s): `web/OrdersList.tsx`, `web/OrderDialog.tsx`

## Iteration 2 — 2026-11-06
- Question: Q-903-01 asked whether orders can be edited on the device.
- Finding: No; the device shows the order read-only. Resolves Q-903-01.
- Change: Removed the edit button from the device detail.
- Driver: open question resolved
- Affects concept: yes (behavior)
- Screen(s): `mobile/OrderDetailScreen.tsx`
