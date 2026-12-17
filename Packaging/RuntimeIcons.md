This file is written in English only.

# GUJO RustDesk runtime icons (public macOS build)

`AppIcon.png` (1024 × 1024, SHA-256 `808eb0ab105ac7f66036005c86912de02ae79e4fa977dc8a0d9f46d98e17635b`)
is the approved artwork from `AppIcon.svg`, adapted from Phosphor Icons 2.1.1 Fill
under the MIT license in `Phosphor-LICENSE.txt`. The public app ships this notice.

`brand_macos_public_app` embeds that PNG unchanged in Flutter's existing `assets/icon.svg`.
The wrapper avoids unsupported SVG masks and keeps the asset manifest intact. Do not ship
`assets/icon.png`: the tray loader would take that color tile before its template.

`MenuBarTemplate@2x.png` is a black alpha mask for the tray library's 18-point NSImage.
To reproduce it from `AppIcon.png`, take the center 768 × 768 pixels (origin 128,128),
convert to sRGB and sample a 12 × 12 grid at subpixel centers in each of 36 × 36 output
pixels, using the containing source pixel. Count samples with alpha above 0.5 and
max(R,G,B) − min(R,G,B) above 0.25 on a 0–1 scale. Set alpha to that coverage rounded
to the nearest byte, RGB to zero. This drops the neutral tile, leaves the cursor cut out
of the monitor, and lets AppKit provide the foreground color in both appearances.
