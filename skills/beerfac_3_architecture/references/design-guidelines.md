# Design guidelines: deep modules

Principles of John Ousterhout's *A Philosophy of Software Design*, applied to system
architecture. `beerfac_architecture` reads this file before judging system fit (Workflow
§ 2 in `SKILL.md`) and applies it again in Workflow § 4. Each rule applies to services, modules, boundaries, and
interfaces; code-level details stay with implementers.

## Terms

- **Module:** an architectural unit with an interface and implementation (a service,
  package, or subsystem).
- **Interface:** everything a caller must know—operations, parameters, invariants,
  ordering, error modes, configuration, and performance expectations. Cross-repository
  contracts are interfaces.
- **Deep module:** substantial functionality behind a small interface. **Shallow:** an
  interface nearly as complex to learn as its implementation.
- **Information hiding:** a design decision encapsulated inside one module so it can
  change without affecting callers. **Leakage:** one decision exposed across modules,
  forcing them to change together.
- **Complexity:** anything making the system hard to understand or modify. It shows as
  **change amplification** (one change, many places), **cognitive load** (much context
  needed for a safe change), and **unknown unknowns** (unclear what else must change),
  caused by **dependencies** and **obscurity**.

## Complexity

1. **Judge options by complexity.** Compare architectural options on the three symptoms,
   weighted by how often the area is read and changed—not lines of code or effort.
2. **Complexity is incremental.** It arrives as small, locally defensible exceptions.
   Avoid "only for this PROJ" branches, flags, or special cases in shared modules.
3. **Strategic over tactical.** Meeting current PRDs is not enough; leave a structure
   future PROJs can build on, as if the system were designed with this change in mind.

## Modules

4. **Make modules deep.** Weigh what callers gain against what they must learn. Apply
   the deletion test: if removing a module eliminates complexity, it is a pass-through;
   if complexity reappears in callers, it earns its place.
5. **Hide information.** Give each module a decision to encapsulate—a format, protocol,
   storage layout, policy, or external system's quirks. Split by what a module knows,
   never by execution order (a read-process-write split leaks the shared format).
6. **Design somewhat general-purpose interfaces.** Shape the interface around the
   general problem while building only what current PRDs need. Ask: what is the simplest
   interface that covers all current needs, in how many situations will this operation
   be used, and is it easy to use for today's case?
7. **Separate general from special purpose.** Keep rules needed only by this PROJ or a
   single caller with that caller, outside shared modules.
8. **Different layer, different abstraction.** Each layer must offer a distinct
   abstraction from the one below. Pass-through layers or data threaded through unused
   layers signal a bad boundary.
9. **Pull complexity downward.** A simple interface matters more than a simple
   implementation. Decide inside the module instead of exposing flags, configuration
   parameters, or errors callers must handle.
10. **Better together or better apart.** Keep pieces together when they share
    information, are always used together, overlap in concept, or cannot be understood
    apart. Split when independent. Every split costs an interface, the code to coordinate
    the parts, and distance between related logic; a new service is the most expensive
    split.

## Interfaces and clarity

11. **Make the common case simple.** Frequent uses need the fewest operations and
    parameters; rare cases may cost more.
12. **Define errors out of existence.** Choose semantics where awkward edge cases become
    normal behavior (e.g., deleting a missing record succeeds). Handle remaining errors
    low in the stack or in one place, and design special cases out rather than
    documenting them.
13. **Design it twice.** Before fixing a module's boundary or interface, sketch a
    fundamentally different alternative and compare both on depth, information hidden,
    and existing code changed.
14. **Describe the interface first.** State in a few sentences what a module does and
    what callers must know before how it works. A long description relying on internals
    means the design is unfinished.
15. **Use precise, consistent names.** Draw names from the system glossary and use one
    name per concept everywhere. Difficulty naming a module points to an unclear purpose.
16. **Stay consistent and obvious.** Follow existing repository conventions rather than
    inventing a second style. A reader's first guess about what a module owns and where
    behavior lives should be right.

## Process

17. **Increments are abstractions, not features.** Plan a module as a whole abstraction
    in the wave that first needs it, instead of growing it one feature at a time across
    waves.
18. **Simple first, fast where it counts.** A simple design is usually fast enough.
    Design around a critical path only where a requirement or a measurement names one.

## Red-flag check

Run this on the draft architecture. Fix each hit, or state in the decision why it stays.

| Red flag | In an architecture |
|---|---|
| Shallow module | a new module or service whose interface is as wide as its functionality: a wrapper, CRUD pass-through, or one service per entity |
| Information leakage | two modules or repositories both know one format, schema, protocol, or rule, so changing it touches both |
| Temporal decomposition | modules split along execution steps instead of along what each encapsulates |
| Overexposure | using the common case requires knowing rarely used options |
| Pass-through | a layer or service that only forwards calls, or data threaded through parts that do not use it |
| Repetition | the same logic or rule placed in multiple modules |
| Special-general mixture | PROJ-specific or caller-specific rules placed inside a shared, general module |
| Conjoined modules | one module cannot be understood or changed without reading another |
| Summary repeats the title | a decision's Summary adds nothing to its heading |
| Implementation in the interface | a module is described by how it works instead of what callers must know |
| Vague name | a name such as manager, helper, handler, data, or utils that fits anything |
| Hard to name or describe | no precise name fits, or describing the interface takes several paragraphs |
| Nonobvious behavior | a reader cannot tell where a behavior lives or what a module owns |
