# Sketches

In the concept's `Experience Per UI` section, sketch every screen the selected direction adds or changes (or each candidate's, under `Candidate Directions`), per front (web, desktop, mobile), in the two Shape Up forms:

- **Breadboard**: the places (screens, dialogs, panels), the affordances on each (buttons, fields, badges, lists) and the connections between them, as a Mermaid flowchart or an indented list.
- **Fat-marker sketch**: an ASCII wireframe in a code block that shows only which elements sit where. Leave out colours, fonts, spacing, icons and final wording; label elements in plain words. Mobile sketches fit a narrow phone screen.

Name the existing screen or component each one builds on (look it up in the code), or mark it **new** when the direction adds a screen, module or way to interact that does not exist yet, and say where users reach it from.

A sketch is rough on purpose so the team can still design within it; when you notice yourself adding detail, stop. It fixes what the screen must hold, not its container or layout: `beerfac_visual-companion` still explores the interactive variants, and `beerfac_prototyping` the final shape.

````markdown
#### <Front> - <screen>
Builds on: `<repo/path>`

Breadboard:
```mermaid
flowchart LR
  A["Place: Object list<br/>- status badge"] -->|tap badge| B["Place: Status breakdown<br/>- affected sub-objects"]
```

Fat-marker sketch:
```text
+------------------------------------+
| Object list              [filter]  |
| > Reservoir A   [!] 2 not working  |
| > Pump station B    all working    |
+------------------------------------+
```
````
