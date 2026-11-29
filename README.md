# Art Framer

A small macOS app to frame digital artworks: flat border or bevelled mat, drop shadow,
and a frame with relief.
A graphical app to adjust and preview, and a command-line tool for batch processing.

- Fast on very large images (~150 Mpx rendered in 0.15 s, 1–2 s including JPEG export).
- The artwork's pixels are copied unchanged; the color profile (sRGB, Display P3,
  Adobe RGB…) and metadata are preserved; the EXIF orientation is applied.
- JPEG (adjustable quality) or PNG output, 8 bits.

Requirements: macOS 14+, Xcode or the Command Line Tools (Swift 6).


## Installation

```sh
scripts/build-app.sh             # builds dist/ArtFramer.app and dist/artframe
scripts/build-app.sh --install   # … then installs the app into ~/Applications
                                 #     and artframe into /opt/homebrew/bin
```

The installation folders can be changed with `APP_DIR` and `BIN_DIR`:
`APP_DIR=/Applications BIN_DIR=/usr/local/bin scripts/build-app.sh --install`.
If the installed app is running, it is quit before the update and relaunched afterwards.

Without installing: `swift run -c release ArtFramer [image] [preset.json]`
and `swift run -c release artframe …` (always use `-c release`: debug mode is much slower).


## Graphical app

- Open an image: ⌘O, drag and drop into the window, or "Open With" from the Finder.
- Left panel: border (uniform, or separate left/right and top/bottom), drop shadow
  (requires a border), frame (disabled by default), export format.
  Each dimension is expressed in **px** or in **%** of the image's shortest side;
  switching units keeps the visible size.
- Two border kinds:
  - **Flat**: the border lies under the image, and the image casts its shadow onto it;
  - **Mat**: the border lies over the image, with a recessed bevel around
    the window (taken from the border: the artwork stays fully visible), and the mat
    casts its shadow onto the image.
- The frame has 4 shades meeting along diagonals in the corners; light comes from above
  (top left), as for the shadow and the bevel: top darkest, bottom lightest. The "Relief"
  setting controls the difference (0 = flat frame).
- Real-time preview on a reduced version of the image. Zoom with the trackpad (pinch,
  two-finger double tap), the slider below the preview or the keyboard (⌘+, ⌘−, ⌘0 to fit);
  two-finger scrolling.
- Undo / Redo (⌘Z, ⇧⌘Z) for all settings, presets included; dragging a slider counts as
  a single step.
- Export at full resolution: ⌘E.
- **Presets** menu: built-in presets, load (⇧⌘O) / save (⌘S) a JSON file,
  reset. A `.json` file dropped into the window is loaded as a preset.
- The last settings are remembered between sessions.
- Interface in English or French: app menu > Settings… (⌘,), "System" follows the macOS
  language. The macOS menu items (Edit, Window…) switch at the next launch.


## Command line

```sh
artframe -p galerie-blanche photo.jpg                 # built-in preset
artframe -p my-style.json folder/                     # JSON preset, every image in the folder
artframe -p my-style.json -r -o framed folder/        # subfolders included, output into framed/
artframe -p bois-clair -f png photo.jpg               # forced format
artframe -p noir-mat -q 95 *.jpg                      # forced JPEG quality
artframe --list-presets                               # built-in presets
artframe --print-preset bois-clair > my-style.json    # starting point for a preset
artframe --help
```

| Option | Purpose |
|---|---|
| `-p, --preset` | JSON file, or name of a built-in preset (required) |
| `-o, --output` | output folder (default: the folder of each image) |
| `-f, --format` | `jpeg` or `png` (default: the preset's) |
| `-q, --quality` | JPEG quality 0–100 (default: the preset's) |
| `-s, --suffix` | suffix of the produced files (`_framed` by default, `_encadre` in French) |
| `--overwrite` | replaces existing outputs (otherwise they are skipped) |
| `-r, --recursive` | scans subfolders |
| `-j, --jobs` | images processed in parallel (at most 4 by default) |

Safety: the source image is never replaced; in a folder, files that already carry the
suffix (or `_framed` / `_encadre`) are skipped; two images producing the same output name
are reported.

Messages follow the macOS language (English or French); `ARTFRAMER_LANG=en` or
`ARTFRAMER_LANG=fr` forces the language (this also works for the app).
The exit code is non-zero if any image failed.

Input formats recognized in folders: JPEG, PNG, TIFF, HEIC, WebP, BMP.


## JSON presets

The built-in presets are also in `Presets/`. All keys are optional: a missing key takes
its default value.

```json
{
  "version": 2,
  "border": {
    "kind": "mat",
    "color": "#FFFFFF",
    "mode": "uniform",
    "uniform":    { "value": 12, "unit": "percent" },
    "horizontal": { "value": 10, "unit": "percent" },
    "vertical":   { "value": 10, "unit": "percent" },
    "bevel":      { "value": 0.5, "unit": "percent" },
    "bevelRelief": 0.2
  },
  "shadow": {
    "enabled": true,
    "color": "#000000",
    "opacity": 0.35,
    "offsetX": { "value": 0.3, "unit": "percent" },
    "offsetY": { "value": 0.5, "unit": "percent" },
    "blur":    { "value": 0.8, "unit": "percent" },
    "spread":  { "value": 0,   "unit": "px" }
  },
  "frame": {
    "enabled": true,
    "color": "#1A1A1A",
    "width": { "value": 2.5, "unit": "percent" },
    "relief": 0.12
  },
  "export": { "format": "jpeg", "jpegQuality": 92 }
}
```

- Dimensions: `"unit": "px"` (pixels of the source image) or `"percent"` (% of the image's
  shortest side: the same preset adapts to every size).
- `border.kind`: `flat` (flat border under the image, default) or `mat` (mat over the image).
  `bevel` = thickness of the mat bevel (taken from the border), `bevelRelief` = contrast of
  its shades, 0 to 1.
- `border.mode`: `uniform` (uses `uniform`) or `separate` (`horizontal` = left and right,
  `vertical` = top and bottom).
- Shadow: positive `offsetY` = downwards; `blur` works like the CSS blur (the shadow spreads
  about `blur` beyond the edge); `spread` grows the shadow before blurring. Flat border: shadow
  of the image on the border; mat: shadow of the mat on the image. Disabled without a border.
- `frame.enabled` is `false` by default; `frame.relief` = difference between the shades of the
  4 sides, 0 to 1 (0 = flat frame).
- Compatibility: a preset with `"version": 1` keeps the old behavior (frame enabled and flat
  when `enabled` / `relief` are missing).
- Colors are sRGB `#RRGGBB`, converted to the image's profile on export.


## Development

```sh
swift build
swift test
ARTFRAMER_PERF=1 swift test -c release -Xswiftc -enable-testing --filter Performance
```

- `Sources/FramerCore`: engine (settings, layout, analytic shadow, rendering, loading/export).
- `Sources/ArtFramer`: SwiftUI app.
- `Sources/artframe`: command-line tool.
- `scripts/`: building the app bundle and the icon.

App development tools (environment variables, no effect otherwise):
`ARTFRAMER_SNAPSHOT=snapshot.png` saves a snapshot of the window after 3 s,
`ARTFRAMER_APPEARANCE=light|dark` forces the appearance, `ARTFRAMER_WINDOW_SIZE=1200x800`
resizes the window, `ARTFRAMER_SNAPSHOT_SCROLLS=1` also saves the content of each scroll view
(the glass backdrop under the toolbar cannot be captured), `ARTFRAMER_DUMP_MENUS=1` prints the
menu bar, `ARTFRAMER_DUMP_VIEWS=1` prints the view hierarchy. Example:
`open -n --env ARTFRAMER_SNAPSHOT=/tmp/ui.png -a dist/ArtFramer.app image.jpg`.

The files in `Presets/` must stay identical to the presets defined in
`BuiltInPresets.swift` (checked by the tests); after a change:
`for p in $(dist/artframe --list-presets | cut -d' ' -f1); do dist/artframe --print-preset $p > Presets/$p.json; done`.


## License

MIT — see [LICENSE](LICENSE).
