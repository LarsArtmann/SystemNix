# Brand

Logo and visual identity for SystemNix, introduced 2026-12-24.

## Concept

**System on top of Nix.** The mark is the wordmark's own **S**, set in the
system's terminal typeface and cut at mid-height. The lower half, lavender, is
the base every host shares: Nix and `platforms/common`. The upper half, blue,
is the platform that stands on it: NixOS, macOS. One letter, two halves, one
system.

## Variants

| File             | Purpose                                                                 |
| ---------------- | ----------------------------------------------------------------------- |
| `mark.svg`       | Icon-only mark on a 64×64 grid (avatars, tiles, favicons)               |
| `logo-light.svg` | Horizontal lockup for light pages, wordmark in Catppuccin Latte inks    |
| `logo-dark.svg`  | Horizontal lockup for dark pages, wordmark in Catppuccin Mocha inks     |

The mark is the same in all three files: its dark tile carries its own
contrast, so it sits unchanged on light and dark surfaces. Embed the lockups
with the `<picture prefers-color-scheme>` pattern (see the top of the root
`README.md`), never as plain text.

## Construction

- **Mark**: the `S` of JetBrains Mono ExtraBold, cap height 42.3 units (ink
  29.4 × 43.5), centered on the tile and split at `y = 32` with a `clipPath`.
  Upper half `blue`, lower half `lavender`.
- **Tile**: rounded square, `58 × 58` at `(3, 3)`, corner radius `15`,
  vertical gradient from `base` to `crust`, `surface0` border of `1.5`.
- **Wordmark**: "SystemNix" in JetBrains Mono ExtraBold at 30 units (cap
  height 21.9), starting at `x = 74`, baseline at `y = 40.25`, `0.6 em` per
  letter. "System" in the text color, "Nix" in lavender.
- **Outlines, not text**: every letter is a path. GitHub, Forgejo and image
  contexts never load a font for an SVG, so a `<text>` wordmark would fall
  back to whatever the viewer has installed; outlines render identically
  everywhere (verified in headless Chromium and Firefox, and with librsvg).

## Colors

| Token      | Mocha (dark lockup) | Latte (light lockup) | Use                        |
| ---------- | ------------------- | -------------------- | -------------------------- |
| `blue`     | `#89b4fa`           |                      | upper half of the S        |
| `lavender` | `#b4befe`           | `#7287fd`            | lower half of the S, "Nix" |
| `text`     | `#cdd6f4`           | `#4c4f69`            | "System"                   |
| `base`     | `#1e1e2e`           |                      | tile gradient, top         |
| `crust`    | `#11111b`           |                      | tile gradient, bottom      |
| `surface0` | `#313244`           |                      | tile border                |

The Mocha column is `platforms/common/theme.nix`, the system theme whose
accent is `lavender`. The Latte column is Catppuccin Latte, used only where a
light page needs darker inks; the light lockup keeps at least 3.2:1 between
every ink and a white page, the dark lockup at least 10.5:1 on GitHub's dark
page color.

## Invariants

- Always the S of the wordmark's typeface, cut horizontally at mid-height:
  blue above, lavender below. Never swap the halves, rotate the S, or add a
  third color to it.
- Always the rounded tile, with the same radius and border. The S never sits
  bare on a page.
- Change colors by editing `fill`, `stop-color` and `stroke` values. Never
  retype the wordmark in another font and never reintroduce `<text>`.
- The three files are edited together: the mark's geometry is identical in
  `mark.svg` and in both lockups.
- Keep clear space around the mark of at least a quarter of the tile's width,
  and never place it on a busy background.

## Regenerating the outlines

The paths come from `JetBrainsMonoNerdFont-ExtraBold.ttf` (nerd-fonts 3.5.0 on
JetBrains Mono 2.304, SIL OFL 1.1). Each glyph was drawn through fontTools'
`SVGPathPen` under `TransformPen(scale, 0, 0, -scale, x, baseline)` and placed
by plain advance width (monospace, no kerning). To change the wordmark's text
or size, regenerate the paths that way; do not edit path data by hand.

## Not wired yet

- Repository avatar and social preview on GitHub: both need a PNG upload by
  the owner (a 1024 px render of `mark.svg` and a 1280 × 640 lockup).
- A dashboard tile: PapDashboard has no SystemNix tile, so the mark has no
  `services.papdashboard.extraIcons` entry.
