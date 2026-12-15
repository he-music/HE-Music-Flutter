# Starlit Melody Asset Provenance

This directory currently contains the approved light evaluation build, a user-confirmed dark runtime evaluation candidate, and deterministic light/dark real-UI previews. It does not contain a production dark wallpaper, animation, or custom SVG icon catalog.

## Light Provider Source

- Path: `assets/skins/starlit_melody/sources/wallpaper_light_provider.png`
- SHA-256: `ef01feb3bc440b514881287d9bf2c271fc3c8b25fa94e890722e6f41b3577820`
- Actual dimensions: `941x1672`
- Provider route: configured OpenAI-compatible Image API
- Model: `gpt-image-2`
- Request: `2160x3840`, `quality=high`, `size-policy=warn`, one image
- Prompt: `.trellis/tasks/07-28-anime-skin/references/starlit_melody_wallpaper_light_prompt.txt`
- Prompt SHA-256: `15157a1eef1fa586740101ee30aa5db2e247392faa376263df1788dbf92eac47`
- Approval: light character and composition approved by the user on 2026-07-28 for an in-App evaluation build

The provider returned a smaller image than requested. The source is retained unchanged and is not described as native 4K.

## Light Production Derivative

- Path: `assets/skins/starlit_melody/wallpaper_light.webp`
- Encoding: lossless WebP from the approved production PNG.
- SHA-256: `c3ae19332c62abd56971b5258b1ebf4d45230d646170c848f375f9ab354ac061`
- Actual dimensions: `1882x3344`
- `upscaled=true`
- Scale factor: `2x`
- Face restoration: disabled
- Resize helper: `openai-image-api/scripts/resize_image.py`
- Resize backend: ImageMagick `7.1.2-13 Q16-HDRI`
- Resize parameters: exact `1882x3344`, `quality=95`
- Metadata normalization: `-strip -define png:exclude-chunk=time,date`
- Deterministic replay: independently resized and normalized output matched byte-for-byte with the same SHA-256

No generative enhancement, face repair, spatial crop, or composition change was applied during production resizing.

## Real UI Previews

- Generation: real routed Flutter home scene through `make skin-previews`
- Shared wallpaper surface revision: MiniPlayer uses 90% of each skin's configured opacity; bottom navigation uses 85%. This applies to Material and Cupertino and custom image skins, with existing blur retained; solid skins stay opaque. The pair was re-exported using `export wallpaper skin selection previews`.
- Actual dimensions: `360x640` for both previews
- UI revision: Material uses Discover / Library / My navigation with a 64 px content height, 24 px icons, and its selection indicator, translucent navigation and an independent frosted mini player card (light/dark opacity: card 0.648/0.612, navigation 0.442/0.408) with 12 px horizontal margins, 8 px vertical margins, 16 px corner radius and 60 px minimum height, and compact recommendation / browse TabBar and secondary platform FilterChips; wallpaper and palette provenance is unchanged
- Light preview: `assets/skins/starlit_melody/preview_light.webp`
- Light preview SHA-256: `4bb97ed19e0f7038235cd4cd7dc840b72c412b291ea44db23ed685f986c7384d`
- Dark preview: `assets/skins/starlit_melody/preview_dark.webp`
- Dark preview SHA-256: `8640874f0d37032b106e1c46cae847312b6ca0157e488daf2c02b324d71f7740`
- Light tokens: Ice Rail primary `#00677A`, Berry Signal secondary `#B72F5B`, Ink text `#17202A`, transparent scrolling content surface
- Dark tokens: Ice Rail primary `#78D5E7`, blue-gray fixed surfaces, Mist text `#F0EDF5`, transparent scrolling content surface
- Approval status: the light preview and current dark evaluation appearance were approved by the user on 2026-07-28. The current preview revision also removes decorative outlines when content backgrounds are disabled; it does not imply renewed visual acceptance

## Dark Runtime Evaluation Candidate

- Path: `assets/skins/starlit_melody/wallpaper_dark_evaluation.webp`
- Encoding: lossless WebP from the approved evaluation PNG.
- Candidate source: `.trellis/tasks/07-28-anime-skin/outputs/wallpaper_dark_graded_candidate_v1.png`
- SHA-256: `ba8bbbbf6d5cc62507b79bcaf55ed2e75bb9885e56d8e991a94287d1631a49dd`
- Actual dimensions: `941x1672`
- `upscaled=false`
- Image API generation/edit call: not used
- Processing: deterministic whole-image ImageMagick grade plus a fixed-coordinate star overlay; no local character mask, halo, crop, warp, face restoration, or generative enhancement
- Runtime promotion: byte-for-byte copy requested by the user on 2026-07-28 for on-device Gate B evaluation
- Approval status: current on-device evaluation appearance confirmed by the user on 2026-07-28; not a production dark wallpaper

The deterministic grade command, star-overlay parameters, rejected halo experiment, replay result, and review hashes are recorded in `.trellis/tasks/07-28-anime-skin/references/starlit_melody_dark_grade.md`.

## Deferred Production Scope

- `wallpaper_dark.webp` does not exist. Dark mode and its real-UI preview use the original-size evaluation candidate until production upscaling is approved.
- `icons/` does not exist. All 81 semantic roles inherit their classic Material icon fallback.
- No Rive asset is declared. Both evaluation backgrounds are static.
- Only the light production wallpaper, original-size dark evaluation candidate, and two real-UI previews are declared in `pubspec.yaml`; provider sources and task review artifacts remain outside the runtime bundle.
