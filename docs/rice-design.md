# Rice design doc

## Grid unit: the 9×16 cell

Every UI element is built from 9×16 px cells, the IBM VGA text-mode character cell. The cell is the smallest unit of layout.

- Widths are whole multiples of 9 px and heights whole multiples of 16 px.
- Positions, padding, margins and gaps snap to the cell grid. Nothing is offset by a partial cell.
- Sizes are stated in cells, for example a bar that is 1 cell tall (16 px) or a panel that is 40×12 cells (360×192 px).
- Future pixel art (icons, borders, decorations) is drawn to fill whole cells, so it lines up with text and other elements.

## Font

All UI text uses **PxPlus IBM VGA 9x16** at 16 px, from `ultimate-oldschool-pc-font-pack`. Each glyph fills exactly one cell.

- A proportional font breaks the look: letters crowd or leave gaps inside their cells. When text looks crowded, check the font first.
- Text is rendered without smoothing, so the pixels stay crisp.
- Box-drawing lines are drawn one character per cell. They then sit on the grid and join, whatever the font's own spacing.

## Frames

Frames use CP437 box-drawing characters.

- **Double lines** (`╔ ═ ╗ ║ ╚ ╝`) mark the main element, such as the launcher's search bar.
- A framed bar is 3 cells tall: frame, content, frame.
- Content starts 2 cells in from the frame: the frame cell, then one blank cell.

## Colour and emphasis

Emphasis comes from **inverted colours**, as on a highlighted DOS menu item. Lines and underlines are not used for it.

- The main element is inverted: an accent fill with dark text and a dark frame.
- Inside an inverted element, normal colours (dark fill, accent text) mark the active item. An example is the current tab before the `>` prompt.
- The selected item in a list is inverted.
- Other options read as plain bracketed text, such as `[Windows] [Files]`.
- Underlines made the results harder to read and were removed. Don't use them to separate items.

## Lists

- Each list item is **one cell row**: icon, title on the left, subtitle right-justified at the far end.
- The title gets the space it needs first. The subtitle takes what is left, after a gap of at least 2 cells, and is shortened with `…`.
- One blank cell row separates items.
- Items span their container, minus one cell on each side, so they line up inside its frame.
- Icons are 16×16 px, centred in a 2-cell slot (18×16).

## Backdrops

Items floating straight on the wallpaper are hard to tell apart from the desktop. Group them on one shared backdrop instead.

- **One backdrop** sits behind the whole group (bar and results), in the theme's background colour, mostly opaque (0.95).
- Items on it are see-through, so they don't double up and look darker than the gaps between them. Only the selected item has its own fill.
- The backdrop extends **1 solid spacer cell** past its contents on every side.
- After the spacer, the backdrop **dithers out** over 3 more cells on all four sides. It uses a 4×4 ordered (Bayer) dither with one coverage step per cell: 75%, 50%, 25% of pixels. In the corners, the thinner fade wins.
- Clicks on the backdrop count as inside the element. Only clicks outside it dismiss it.

## Pixel-art details

- **Don't use the CP437 shade characters** (`░ ▒ ▓`) for fades. In 9×16 mode they leave the 9th pixel column blank, which puts a vertical gap stripe in every cell. Draw dithers pixel by pixel instead.
- Only the box-drawing characters fill the 9th column, so they are the only characters that join edge to edge horizontally.
- Underline-style accents belong in a cell's bottom 2 pixel rows, where VGA drew its cursor.
