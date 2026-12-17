This file is written in English only.

# GUJO RustDesk runtime icons (public macOS build, Windows build)

`AppIcon.png` (1024 × 1024, SHA-256 `808eb0ab105ac7f66036005c86912de02ae79e4fa977dc8a0d9f46d98e17635b`)
is the approved artwork from `AppIcon.svg`, adapted from Phosphor Icons 2.1.1 Fill
under the MIT license in `Phosphor-LICENSE.txt`. The public app ships this notice.

`write_gujo_icon_svg` in `build.py` embeds that PNG unchanged in Flutter's existing `assets/icon.svg`
(SHA-256 `2218e038d4637172e01896b06f9045c8242cb1b109634a48b71efb3c2d3b7501`); `brand_macos_public_app`
and `brand_windows_release` (the Windows build, which also ships `Phosphor-LICENSE.txt` beside
`rustdesk.exe`) both call it.
The wrapper avoids unsupported SVG masks and keeps the asset manifest intact. Do not ship
`assets/icon.png`: the tray loader would take that color tile before its template.

`MenuBarTemplate@2x.png` is a black alpha mask for the tray library's 18-point NSImage.
To reproduce it from `AppIcon.png`, take the center 768 × 768 pixels (origin 128,128),
convert to sRGB and sample a 12 × 12 grid at subpixel centers in each of 36 × 36 output
pixels, using the containing source pixel. Count samples with alpha above 0.5 and
max(R,G,B) − min(R,G,B) above 0.25 on a 0–1 scale. Set alpha to that coverage rounded
to the nearest byte, RGB to zero. This drops the neutral tile, leaves the cursor cut out
of the monitor, and lets AppKit provide the foreground color in both appearances.

`AppIcon.ico` (SHA-256 `510846fd6a0fef4ee6724355b8b42a66116ae59124c169863a0890b0440d8ba5`) is the Windows
icon: the tray (`src/tray.rs`), `rustdesk.exe` (`flutter/windows/runner/Runner.rc`), the portable
installer (`libs/portable/build.rs`) and the MSI (`res/msi/preprocess.py`). Linux keeps upstream's
`res/tray-icon.ico`, and the main and public Mac apps keep their own icons. To reproduce it from
`AppIcon.png` with Pillow 11.3.0: resize the RGBA image to 16, 20, 24, 32, 48 and 256 pixels square
with `Image.Resampling.LANCZOS`, save each as PNG with default options, and write an ICO directory
in that order (planes 1, 32 bits per pixel, a width and height byte of 0 for 256) followed by the PNGs.
The tray decodes the largest frame, as upstream does with a custom client's `icon.png`.
