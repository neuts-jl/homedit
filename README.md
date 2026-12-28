# homedit

**Simple house plan editor**, written in Lua 5.4 and made with [formedit](https://sourceforge.net/projects/formedit/). Draw the walls, doors and windows of a house, name the rooms, add furniture, and export the plan to PDF. homedit is a single standalone Windows 64-bit exe: nothing to install.

## Download

The compiled binary (`homedit-win64`, with a demo plan, the languages and the furniture library) is available on SourceForge:

- Project page: [sourceforge.net/projects/homedit](https://sourceforge.net/projects/homedit/)
- Latest version: [Download](https://sourceforge.net/projects/homedit/files/latest/download)
- All versions: [Files](https://sourceforge.net/projects/homedit/files/)

## Features

- **Walls, doors and windows**: walls, partitions, doors, windows, entrance door, garage door, French window and plain passage. The construction can be locked while you place the furniture.
- **Rooms computed for you**: the rooms are the areas closed by the walls, with their surface. A tool gives each room a name.
- **Floor area and living area**: both are given for each room, each level and the whole house. Under the roof, only the part that is high enough (1.80 m in French, 60 in in English, 1.50 m in Spanish: set by the language file) counts as living area.
- **Levels**: basement, cellar, floors; the walls of the neighbouring level can be shown behind the plan.
- **Roof**: multi-slope, 2 or 4 slopes, with its height, thickness, overhang and tile colour (a palette). *Apexes* placed on the top level set where the slopes meet, and roof windows can be added.
- **2D objects**: furniture and fittings to place on the plan, from a library in the `objects` folder (one `*.homeditobj` file per category: kitchen, living room, bedroom, bathroom, WC, office, stairs, outdoor, vehicles...).
- **Dimensions and units**: inside, outside and opening dimensions on the plan; metric or feet and inches, set by the language file; plan stored in cm.
- **Measuring tool**: the distance between two points, snapped to the walls, openings and objects (Shift: no snapping).
- **Background image**: a scan or an existing plan (PNG, JPG, BMP, GIF, TIFF) under the drawing of a level, to trace it: drag along a known length and give its real length to set the scale, then move it, rotate it, straighten a crooked scan (drag along a wall), make it lighter or hide it. It is not in the PDF nor in the 3D view.
- **PDF export**: prints the plan to a PDF file, at the largest standard scale that fits the paper, with the areas in the title block.
- **3D view**: a toolbar button opens the plan in your web browser (WebGL): orbit, top view, wall cut, levels, roof, furniture with the details of the 2D drawings, and a walk through the house with a 2D mini-map (click it to move).
- **Sweet Home 3D import**: opens `.sh3d` files.
- **Plain Lua plan files**: a plan is a Lua file (`.homedit`), easy to read and to process; `housedemo.homedit` is an example.
- **Languages**: English, French and Spanish (`langs` folder).
- **Edit**: undo / redo, cut / copy / paste / duplicate, arrow keys to move by 1 cm, zoom with the mouse wheel, drag the background to pan, right click for the menu of an element.

## Keys

| Key | Command |
|---|---|
| Del | delete |
| Ctrl+X / C / V / D | cut / copy / paste / duplicate |
| Ctrl+Z / Ctrl+Y | undo / redo |
| Ctrl+N / O / S | new / open / save |
| Ctrl+P | print (with the PDF reader) |
| Arrows | move by 1 cm |
| R | rotate the object by 90° |
| J | join the selected wall to another one |
| M | measure a distance |
| F | show everything |
| PgUp / PgDn | level above / below |
| 1 .. 9, 0 | tools (0: partition) |
| Shift | place without snapping |
| Esc | cancel, back to the selection tool |

In the 3D walk:

| Key | Command |
|---|---|
| Up / Down, or W / S (Z / S on AZERTY) | walk forward / backward |
| A / D (Q / D on AZERTY) | step left / right |
| Left / Right | turn |
| PgUp / PgDn | look up / down |
| + / - | zoom |

## Sources

| File | What |
|---|---|
| `homedit.form` / `homedit.lua` | the window (made with formedit) and its code |
| `homedit.prjform` | the formedit project |
| `homedit_file.lua` | plan files and Sweet Home 3D import |
| `homedit_units.lua`, `homedit_geom.lua` | units and geometry |
| `homedit_obj.lua`, `homedit_dims.lua`, `homedit_draw.lua` | objects, dimensions, drawing |
| `homedit_edit.lua`, `homedit_levels.lua`, `homedit_props.lua` | editing, levels, properties |
| `homedit_roof.lua` | roof heights and living area under the roof |
| `homedit_measure.lua` | measuring tool |
| `homedit_bg.lua`, `homedit_bgrot.lua` | background image, its rotation |
| `homedit_pdf.lua` | PDF export |
| `homedit_3d.lua`, `homedit3d.html` | 3D view (the page is built into the exe; a copy next to the exe is used first) |
| `sh3d2HomEdit.lua` | Sweet Home 3D conversion |
| `langs\`, `objects\` | languages and furniture library |

The binary is built with [formedit](https://sourceforge.net/projects/formedit/) (*Run > Build exe*), which uses [luatoexe](https://sourceforge.net/projects/luatoexe/). The `lib` folder (skin, skinform...) comes with formedit and is not part of this repository.