---
# dsh-go:managed — delete this line to keep your own edits.
name: pet-theme
description: Turn pet assets into a dsh-go importable pet pack: clawd-on-desk theme, GIF/PNG/WebP sticker packs, frame-by-frame directories, Aseprite exports, or a single image. For 'make this theme into a pet', 'make this sticker pack into a pet', 'can this be imported', and /pet-theme.
---

# Make a pet

Convert an asset directory into a pet pack zip; the user selects it in Settings → Pets → Import. Scripts are under scripts/.

Supported (auto-detected by directory contents; one directory holds only one type):

- clawd-on-desk theme: theme.json + assets/
- Images: GIF / APNG / WebP / PNG, one file per animation; filenames automatically recognize states
  (idle, thinking, working, error, done, sleep, walk, poke, drag, tickle, etc., in Chinese and English)
- Frame-by-frame directory: walk/01.png, hello_01.png; the directory or prefix is the animation name
- Aseprite export: JSON + atlas PNG, animations split by frameTags
- Single image: make a static idle

Unrecognized animations automatically go into the idle mini-show, so nothing is wasted.

## Steps

1. Get the asset directory (if the user gives a link, git clone --depth 1; if a zip, unzip it). If the directory has neither
   theme.json nor images, stop and explain what is supported.
2. Install dependencies only if missing: python3 -m pip install -i https://pypi.tuna.tsinghua.edu.cn/simple Pillow numpy
3. Convert:

       python3 <scripts>/pet_theme_convert.py --input <directory> --out /tmp/pet-pack --id <id> --input-name <name> [--source <link>]

   Pixel art (small images, hard edges) is automatically drawn sharp at its size; other assets are automatically drawn smooth on a 144 canvas.
   Add --crisp to force sharp.
4. Validate; must PASS:

       python3 <scripts>/pet_pack_check.py /tmp/pet-pack/<id> --compat-reactions

5. Package:

       cd /tmp/pet-pack/<id> && python3 -m zipfile -c <output path>/<id>.zip pack.json *.png

   Mobile output goes to /sdcard/Download/KH-Go/.
6. Wrap up: tell the user the import path; author and license are shown at the bottom of the pet page; only do conversions for personal use, and do not package third-party assets
   (especially CC BY-NC-SA fan works) into releases or the marketplace.

## Boundaries

- One directory recognizes only one type of asset; separate mixed contents.
- For a whole sprite sheet, split frames first or export Aseprite JSON.
- States rely on filename matching; when none are recognized, the first image becomes idle and the rest go into the mini-show.
- Do not manually edit the generated pack.json, do not skip validation, and do not upload user assets.
