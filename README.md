# homedit

**Simple house plan editor**, written in Lua 5.4 and made with [formedit](https://sourceforge.net/projects/formedit/). Draw the walls, doors and windows of a house, name the rooms, add furniture, and export the plan to PDF. homedit is a single standalone Windows 64-bit exe: nothing to install.

## Download

The compiled binary (`homedit-win64`, with a demo plan, the languages and the furniture library) is available on SourceForge:

- Project page: [sourceforge.net/projects/homedit](https://sourceforge.net/projects/homedit/)
- Latest version: [Download](https://sourceforge.net/projects/homedit/files/latest/download)
- All versions: [Files](https://sourceforge.net/projects/homedit/files/)

## Features

- **Walls, doors and windows**: walls, doors, windows, entrance door, garage door and French window.
- **Rooms computed for you**: the rooms are the areas closed by the walls, with their surface. A tool gives each room a name.
- **Levels**: basement, cellar, floors.
- **2D objects**: furniture and fittings to place on the plan, from a library in the `objects` folder (one `*.homeditobj` file per category: kitchen, living room, bedroom, bathroom, WC, office, stairs, outdoor, vehicles...).
- **Dimensions and units**: dimensions on the plan, plan stored in cm.
- **PDF export**: prints the plan to a PDF file at the scale you choose.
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
| Arrows | move by 1 cm |
| F | show everything |
| 1 .. 8 | tools |
| Esc | cancel |

## Sources

| File | What |
|---|---|
| `homedit.form` / `homedit.lua` | the window (made with formedit) and its code |
| `homedit.prjform` | the formedit project |
| `homedit_file.lua` | plan files and Sweet Home 3D import |
| `homedit_units.lua`, `homedit_geom.lua` | units and geometry |
| `homedit_obj.lua`, `homedit_dims.lua`, `homedit_draw.lua` | objects, dimensions, drawing |
| `homedit_edit.lua`, `homedit_levels.lua`, `homedit_props.lua` | editing, levels, properties |
| `homedit_pdf.lua` | PDF export |
| `sh3d2HomEdit.lua` | Sweet Home 3D conversion |
| `langs\`, `objects\` | languages and furniture library |

The binary is built with [formedit](https://sourceforge.net/projects/formedit/) (*Run > Build exe*), which uses [luatoexe](https://sourceforge.net/projects/luatoexe/). The `lib` folder (skin, skinform...) comes with formedit and is not part of this repository.