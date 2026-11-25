# PROJ-904 Concept - demo-candidates

## Status
Approved concept

## Feature Seed
Work orders created on the web appear on the technician's device.

## Decomposition Context
- This PROJ's role: single PROJ, no siblings.

## Project Context
- Existing system: web app with an orders list, mobile app with an orders list.

## Problem And Goal
- **Job to be done:** When an order comes in, a technician wants to see it on site without typing it again, so that the work starts with the right data.
- **Problem:** Technicians re-enter orders that office staff already created, which costs time and introduces typos.
- **Goal:** One entry, visible on both.

## Root Cause
Orders are created in two places because the device has no way to receive web orders offline-first.

## Primary Users And Scenarios
Office staff create an order; the technician opens it on the device.

## Current Workflow Or Pain
Double entry, two to three orders a day go missing.

## Success Criteria
- No order is entered twice.

## Scope
### In Scope
- Create an order on the web.
- Show it on the device.
### Out Of Scope
- Editing on the device.
### Later
- Reports.

## Candidate Directions
- A: order dialog on the web, list on the device. Bets on speed of entry.
- B: order wizard on the web. Bets on fewer entry errors.

## Experience Per UI
Web: orders list with a dialog. Mobile: order list and order detail.

## Key Behaviors And Flows
Create order on web, synchronise, open on the device.

## Data, Permissions, And Constraints
Office role creates, technician role reads.

## Key Terms And Disputed Scenarios
- Order: a work order for one object.

## Error Handling And Edge Cases
Device offline: the order appears after the next synchronisation.

## High-Level Implementation Success
- User/stakeholder success: no double entry.

## Handoff Readiness
- Delivery track: full chain (in-repo build)

## Direction Log
Dropped options and superseded decisions: `PROJ-904-direction-log.md`. Not input for later stages.

## Assumptions Confirmed
- Orders are small (under 50 fields).

## Open Questions
- [ ] Q-904-01 · ask: ux · Dialog or wizard for entering an order?

## Risks And Trade-Offs
- Synchronisation delay is accepted.

## Rabbit Holes
| Detail that could blow up the effort | How the design avoids it |
|---|---|
| Conflict handling | Out of scope, device is read-only |

## Testing Focus
Order appears on the device after creation.

## Next Step
- UI feature: beerfac_visual-companion
