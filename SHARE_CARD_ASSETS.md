# Fun Share Card artwork

All five image sets exist under `LifeBar/Assets.xcassets` and are intentionally empty. Cards use a styled canvas until a valid image is available; no Swift edits are needed.

| Asset name | Use | Recommended PNG |
|---|---|---|
| `share_art_victory` | Consumed-item achievement | 1152 × 864, 4:3 |
| `share_art_ko` | Playful discarded-item lesson | 1152 × 864, 4:3 |
| `share_art_monthly` | Monthly receipt illustration | 1152 × 864, 4:3 |
| `share_bg_minimalist` | Optional background texture | 1080 × 1350, 4:5 |
| `share_bg_pixel` | Optional background texture | 1080 × 1350, 4:5 |

The artwork slot is **288 × 216 points**, centered and aspect-fit. Square art also fits with intentional breathing room. For crisp pixel art, use **288 × 216** (or an integer multiple); the pixel theme uses nearest-neighbor interpolation. The complete export is **1080 × 1350 pixels**, a 4:5 PNG suitable for social feeds. Backgrounds aspect-fill the whole card at 12% opacity.

Use transparent, sRGB PNGs for illustrations, with about 8–10% internal padding. Keep text, prices, percentages and branding out of artwork: SwiftUI supplies them. Keep optional textures subtle and low-contrast. Composition should remain readable on both the light Minimalist and dark Retro Pixel canvas.

**Install:** Open Assets.xcassets in Xcode, select the exact image-set name above, and drag your PNG into its universal image well. Xcode updates Contents.json. Alternatively, save named PNGs in a folder and run:

```sh
python3 scripts/install_share_art.py /path/to/art-folder
```

The helper copies recognized PNGs into the existing image sets and updates their manifests. Raw PNG files copied into an asset-catalog folder without a manifest entry are not sufficient. Omitted slots remain empty and use the graceful fallback. Rebuild the app after adding art. No illustrations are generated or bundled by default.

History offers Victory/K.O. cards per recorded outcome and a monthly receipt. Resolution actions offer Share beside Undo. The preview sheet can switch themes independently of the app; Share uses the native share sheet, and Save PNG writes through the Files exporter without requesting photo-library write access. Item cards use HP at the recorded completion/discard time; early discards keep their actual HP. Monthly utilization is consumed outcomes ÷ recorded outcomes, excludes samples, and counts unique batches. Recorded USD values are not cash savings.

Static verification: asset manifests, logical names, source membership, Swift grammar and copy/reference searches. Mac rendering, XCTest execution and sharing destinations still require Xcode/device validation.
