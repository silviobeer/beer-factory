# Inspect a component family

Inventory exports, templates, style sources, tokens and usage sites. Start with high-use primitives, then complex composites and local copies. Include representative healthy components. Trace a real screen through its wrappers to the rendered element and styles. Compare at least two callers where available, including an exception or override. Record paths and lines for both the definition and use. Distinguish direct references from computed or indirect usage.

| Question | Evidence to inspect |
|---|---|
| Can the component change independently? | Trace business data, effects, routing and layout ownership. Show which unrelated callers must change when one screen changes. Check whether a wrapper enforces a useful rule. |
| Can callers express valid states clearly? | Enumerate actual combinations of flags, variants, slots and defaults. Trace conflicting flags, prop forwarding, event ownership and controlled versus internal state. Identify which combinations the contract prevents. |
| Does composition preserve semantics? | Inspect rendered roles, labels, nested interactive elements, IDs, refs, focus entry and return, tab order and keyboard activation. Compare pointer and keyboard paths. |
| Can a style change propagate reliably? | Trace semantic token → alias → value across themes. Inspect specificity, repeated overrides, hard-coded copies and consumer selectors reaching into internals. Check whether equal values represent different roles. |
| Do variants behave consistently? | Compare applicable default, hover, focus, pressed, disabled, loading, empty, error and selected states. Check narrow and wide layouts, zoom, long translations, truncation and reduced motion where supported. |
| Can people read the content? | Apply the readability checks below to real content in each sampled family. |
| Would reuse reduce maintenance? | Compare purpose, semantics and change history before consolidating lookalikes. Contrast the smallest local fix with a shared primitive. Name the invariant a shared abstraction would own. |

## Find missing components

1. **Search beyond exports.** Compare inline markup, local wrappers and repeated groups of primitives across screens. Look for the same element structure, state transitions, event handlers, accessibility wiring or style overrides even when names and copy differ.
2. **Verify duplication.** Cite at least two independent implementations for a duplication claim. Repeated calls to the same component already share its implementation. Identify what must change together and what varies by design. Record concrete costs such as repeated fixes, divergent states or duplicated keyboard logic.
3. **Compare options.** Check the registry, library and local components. Prefer reuse or composing existing primitives when sufficient. Consider an existing variant if it fits the same responsibility. Keep separate implementations when their semantics or change patterns differ.
4. **Propose a component** when a shared responsibility remains. Name it, choose the narrowest common owner, define minimal inputs, events and slots, and identify what stays with callers. Include migration order, protected differences and parity checks. Reject a design that needs caller-specific switches to work.

For example, two lists may each assemble a retry message and button. A shared `RetryNotice` can own layout and accessible grouping while callers retain fetching and error copy. A payment confirmation with a similar layout has different semantics and stays separate.

## Readability checks

- **Contrast.** Compare rendered foreground and background pairs across supported themes, including high contrast where available. Record ratios, token sources and applicable project targets for body text, muted labels, placeholders, errors, badges and focus indicators. Evaluate disabled controls separately. Account for transparency and actual backgrounds.
- **Typography.** Compare computed sizes, weights, line heights, line lengths and spacing with the type scale. Test larger browser defaults and 200% text enlargement. Check whether headings, values, units and helper text remain distinguishable.
- **Reflow.** Test narrow layouts at 320 CSS pixels and increased text spacing. Look for clipping, overlap, lost actions or unnecessary horizontal scrolling. Verify that truncated labels remain available by keyboard and touch.
- **Density.** Compare regular and compact variants with long translations. In tables check numeric alignment and row tracking. In forms check whitespace, label grouping and whether errors stay attached to their fields.

Record the affected task and a reproducible before/after check. A unit choice or compact layout alone is insufficient evidence. Route confirmed defects separately and retain their evidence in the report.

## Evidence

Use existing local stories, fixtures or safe previews when available. Record component, route, state, theme, viewport, command and result. Label source inspection, test results and rendered observations separately. A screenshot cannot prove keyboard behavior. Mark unavailable states unverified. Never infer a defect from file length, prop count, missing stories, a raw value or personal taste alone.

For example, two screens setting the same padding may intentionally implement different densities. Check the documented density scale and what happens when the base button changes. If both callers override a private selector to restore an existing compact variant, cite both and propose using that variant. Preserve deliberate screen-specific spacing.
