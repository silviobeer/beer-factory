# PROJ-903 UI Implementation Handoff — demo-full

## Project Mode
brownfield

## Mockup Runtime
- Execution mode: components
- Start command and working directory: `chain proto dev` from the factory-projects root
- Local preview URL: `http://127.0.0.1:5173/PROJ-903/proto/web`
- Development entrypoints/configuration outside the PROJ folder: none
- Development-only verification: not applicable (the hub build only ships published PROJs)
- Runtime blockers / fallback reason: none

## Screen References
| Screen / state | Source file | Preview URL or HTML file | Screenshot (external component handoff) |
|----------------|-------------|--------------------------|----------------------------------------|
| `web-orders-list` — orders list | `web/OrdersList.tsx` | `/orders` | not required |
| `web-order-dialog` — new order dialog | `web/OrderDialog.tsx` | `/orders/new` | not required |
| `mobile-order-list` — order list on the device | `mobile/OrderListScreen.tsx` | `/orders` (phone frame) | not required |
| `mobile-order-detail` — order on the device | `mobile/OrderDetailScreen.tsx` | `/orders/:orderId` (phone frame) | not required |
| Sitemap | `sitemap.html` | open the file | not required |

## Source References
- Concept: `1_concept/PROJ-903-concept.md`
- Visual Companion decision: none
- Mockups: `web/`, `mobile/`, `shared/`
- Design language: none

## Selected UI Direction
A dialog over the orders list on the web; a list and a detail screen on the device.

## Reuse
- Reuse: OrdersTable — `source: web-app/src/components/OrdersTable.tsx@3f2a9c1` — orders list on the web
- Kit: FloatingButton — `source: app-worker/src/components/buttons/FloatingButton.tsx@c6c6d7f` — new-order button on the device

## New Component Candidates
- New candidate: OrderSyncBadge — no component shows a synchronisation state.

## Design Tokens And Styling
- Use: web-app theme on web, app-worker tokens on the device.
- Avoid: web styles on the device.
- Existing app components and design tokens take precedence over standalone mockup approximations: yes

## Flow Descriptions
Start on `web-orders-list`, press "New order", fill the dialog, save. The dialog shows its success state; the order appears on `mobile-order-detail` after synchronisation (simulated).

## Interaction Contract
- Interaction: save closes the dialog.
- Required states: normal, error, success.
- Responsive/mobile behavior: the device screens use the phone frame.

## Implementation Tolerance
- Mockups define the approved interface structure and interactions; importing real components does not make simulated business behavior production-ready.
- Preserve the selected layout direction unless the user approves a change.

## Demo-Only In Mockup
- The simulated synchronisation delay.

## Open UI Risks
- None.
