# Design guidelines: deep modules

The principles of John Ousterhout's *A Philosophy of Software Design*, applied
to an architecture plan. `beerfac_dev-plan` reads this file before its first
decision (see Module Design in `SKILL.md`). Each rule says what it asks of the
plan. The plan works on services, modules and their interfaces; the same rules
hold for the classes and functions the implementer writes.

## Terms

- **Module:** anything with an interface and an implementation, at any scale: a
  service, a package, a class, a function.
- **Interface:** everything a caller must know to use the module: operations
  and parameters, and also invariants, ordering, error modes, required
  configuration and performance. A contract between repositories is an
  interface.
- **Deep module:** much behaviour behind a small interface. **Shallow:** the
  interface costs about as much to learn as the implementation would.
- **Information hiding:** a design decision lives inside one module, so it can
  change without its callers changing. **Leakage:** the same decision shows in
  several modules, which then change together.
- **Complexity:** whatever makes the system hard to understand and to change.
  It shows as **change amplification** (one change, many places), **cognitive
  load** (much to know before a safe change) and **unknown unknowns** (nothing
  tells you what else must change). It comes from **dependencies** and
  **obscurity**.

## Complexity

1. **Judge every option by complexity.** Compare designs on the three symptoms,
   weighted by how often the affected code is read and changed. Lines of code
   and effort are not the measure.
2. **Complexity is incremental.** It arrives as small exceptions, each
   defensible alone. Plan no "only for this PROJ" branch, flag or special case
   in a shared module.
3. **Strategic over tactical.** Working code is not enough: the plan also has to
   leave a structure the next PROJ can build on. After the change, the system
   should look as if it had been designed with this change in mind.

## Modules

4. **Make modules deep.** For each module the plan adds or reshapes, weigh what
   callers gain against what they must learn. Apply the deletion test: if
   removing the module makes complexity vanish, it was a pass-through; if the
   complexity reappears in every caller, the module earns its place.
5. **Hide information.** Give each module a decision to own: a format, a
   protocol, a storage layout, a policy, an external system's quirks. Split by
   what a module knows, never by the order in which things happen: a
   read-then-process-then-write split makes all three share the format.
6. **Somewhat general-purpose.** Give the interface the shape of the general
   problem and build only what today's PRDs need behind it. Three questions:
   what is the simplest interface that covers all current needs, in how many
   situations will this operation be used, and is it easy to use for today's
   case.
7. **Separate general-purpose from special-purpose.** Rules that only this
   PROJ or one caller needs stay with that caller, outside the shared module.
8. **A different layer, a different abstraction.** Each layer adds something
   the layer below does not offer. A layer that only forwards calls, or data
   handed through layers that do not use it, is a sign the split is wrong.
9. **Pull complexity downward.** A simple interface matters more than a simple
   implementation: the module is written once and called many times. Decide
   inside the module instead of exposing a configuration parameter, a flag or
   an error its callers have to handle.
10. **Better together or better apart.** Keep two pieces in one module when
    they share information, are always used together, overlap in concept, or
    cannot be understood without each other. Split when they are independent.
    Every split costs an interface, the code to coordinate the parts and
    distance between related logic. A new service is the most expensive split.

## Interfaces

11. **Make the common case simple.** The most frequent use needs the fewest
    operations and parameters; rare uses may cost more.
12. **Define errors out of existence.** Choose semantics under which the awkward
    case is a normal one: deleting something already gone succeeds. Handle what
    remains low in the stack or in one place, and design special cases out
    rather than documenting them.
13. **Design it twice.** Before fixing a module's place or its interface, sketch
    a second design that differs in kind, and compare the two on depth,
    information hidden and existing code changed. The first idea is seldom the
    best.
14. **Describe the interface first.** State in a few sentences what a module
    does and what its caller must know, before anything about how it works. A
    description that is long, or needs the implementation to make sense, means
    the design is not finished.

## Readability

15. **Precise, consistent names.** Take names from the system glossary; use one
    name for one thing everywhere. A name that is hard to choose points to a
    module without a clear purpose.
16. **Be consistent with what exists.** Follow the conventions, patterns and
    structure the repository already has. A convention you find better is not
    reason enough for a second one.
17. **Obvious over clever.** A reader's first guess about what a module does and
    where a behaviour lives should be right.
18. **Emphasise what matters.** The document, like an interface, shows what a
    reader needs and leaves out the rest.

## Process

19. **Increments are abstractions, not features.** Plan a module as a whole
    abstraction in the wave that first needs it, instead of growing it one
    feature at a time across waves.
20. **Simple first, fast where it counts.** A simple design is usually fast
    enough. Design around a critical path only where a requirement or a
    measurement names one.
21. **Use patterns and inheritance with care.** Prefer composition to
    implementation inheritance, which leaks the parent's internals into its
    children. Apply a design pattern where the problem has that shape, not for
    its own sake.

## Red-flag check

Run this on the draft. Each hit is fixed, or the decision says why it stays.

| Red flag | In an architecture plan |
|---|---|
| Shallow module | a new module or service whose interface is as wide as what it does: a wrapper, a CRUD pass-through, one service per entity |
| Information leakage | two modules or repositories both know one format, schema, protocol or rule, so a change to it touches both |
| Temporal decomposition | modules cut along the steps of a flow instead of along what each one knows |
| Overexposure | using the common feature requires knowing rarely used options |
| Pass-through | a layer or service that only forwards to the next one, or data carried through parts that do not use it |
| Repetition | the same logic or rule planned in more than one module |
| Special-general mixture | PROJ-specific or caller-specific rules placed inside a shared, general module |
| Conjoined modules | one module cannot be understood or changed without reading the other |
| Summary repeats the title | a decision's Summary adds nothing to its heading |
| Implementation in the interface | a module is described by how it works instead of by what its caller must know |
| Vague name | a name such as manager, helper, handler, data or utils that fits many things |
| Hard to name or describe | no precise name comes, or the description of the interface needs several paragraphs |
| Nonobvious behaviour | a reader could not guess where a behaviour lives or what a module does |
