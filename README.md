# Army of Darkness Defense — modern iOS port (Godot 4.7)

**English** · **[Español](README.es.md)**

A fan-made port of *Army of Darkness Defense* (Backflip Studios, 2011) for current iPhones. The original
game no longer runs on modern iOS: its binary is 32-bit ARMv7. This port builds on the **Godot fan
rebuild** by [Sparky125/aod-rebuild](https://github.com/Sparky125/aod-rebuild) (MIT license), which
reimplements the game in Godot 4.7, and adds an installer that extracts every asset from your own APK,
visual improvements, 120 Hz and an on-phone diagnostic log.

> **Important**
> - Fan project, **non-commercial and for personal use only**. It is not affiliated with Backflip Studios
>   or MGM, who own the game and the film.
> - **This repository contains nothing from the game**: no textures, models, sounds, video or icons. Only
>   code (the rebuild's, with my changes) and tools.
> - You need **your own copy of the game**: the Android APK, version **1.1.1**. The installer extracts
>   every asset from it and converts it to the format the rebuild uses.

---

## What the installer does

1. Checks that your APK is version 1.1.1 (by its SHA-256 hash).
2. Copies the Godot project in this repository (`rebuild/`).
3. Rebuilds `rebuild/assets` from the APK:
   - **Sound**: the 178 OGG files are copied as they are (byte-identical to the rebuild's). One effect is
     converted to WAV.
   - **Textures**: 230 PNGs from the APK become **lossless WebP**. The original rebuild uses lossy WebP
     (quality 0.85), so textures come out slightly better here.
   - **3D models**: the 33 Granny `.gr2` models (Oodle1-compressed) are converted to the 38 `.glb` files
     the game uses, with the same bones, meshes and animations.
   - **Intro video**: the APK's `retina.mp4` to Theora/Vorbis (`.ogv`) with ffmpeg.
   - **Fonts, `.obj` props and app icons**.
4. Generates the **pieces that fly off** when skeletons die (`debris`, 132 images).
5. Generates each unit's **animation strips** (`unit_frames`, 400 images) with the rebuild's own baker
   (`tools/render_units.gd`). A Godot window opens for about 2 minutes.
6. Runs the rebuild's **automatic test**: a bot plays the first wave and has to win it.

### Is it HD?

Yes. The APK's "high" textures have **the same resolution as the iPad HD version**: I checked 199 images
and 192 are the same size. Characters are 3D models drawn in real time at the screen's resolution.

### Why the APK and not the IPA?

The rebuild was made from the Android assets: the APK's sounds and props match the rebuild byte for
byte, and its textures pixel for pixel. The iPad IPA uses a different layout and formats (WAV, PVR). What
reaches your iPhone is the assembled Godot project, exported to iOS.

---

## Step-by-step guide (Windows)

### What you need

| | What for |
|---|---|
| **A Windows 10 or 11 PC** | Rebuilding the project. About 2 GB free. |
| **Git for Windows** | Provides **Git Bash**, where the installer runs: <https://git-scm.com/download/win> |
| **Python 3.9 or later** | The conversions. When installing, tick "Add python.exe to PATH". The installer adds Pillow and NumPy if missing. |
| **ffmpeg ("full" build)** | The video. In PowerShell: `winget install Gyan.FFmpeg` |
| **Godot 4.7.2 standard** (not .NET) | Importing, baking animations and testing: <https://godotengine.org/download> |
| **The game's 1.1.1 APK** | Your copy. Not included here. |

**How to tell your APK is the right one:** its SHA-256 hash is
`4800eac5d52807a7c0d0b4f3e41489a1ce68de7baa0d50b8aa79c4207ebf6bf4`. In PowerShell:

```powershell
Get-FileHash "C:\Users\YOUR_USER\Downloads\army-of-darkness-defense-1-1-1.apk"
```

### Run it

1. Download this repository (**Code › Download ZIP**) and unzip it to a short path, for example `C:\AoD`.
2. In that folder, right-click › **Open Git Bash here**.
3. Paste this command, changing the paths to yours:

```bash
bash instalar.sh --apk "C:/Users/YOUR_USER/Downloads/army-of-darkness-defense-1-1-1.apk" --godot "C:/Users/YOUR_USER/Desktop/Godot_v4.7.2-stable_win64.exe"
```

It takes about 5 minutes. At the end you should see:

```
==> Prueba automática: una oleada jugada por un bot
    [smoke] PASS: wave 1 cleared, killed=6/6, ...
```

The project ends up in `instalado/rebuild`. Options: `--destino FOLDER` to change where it is created and
`--sin-prueba` to skip the automatic test. (The installer's messages are in Spanish.)

### Visual improvements

Compared with the original rebuild:

- **3D characters at the screen's resolution.** The rebuild draws each character into an image at 2 pixels
  per unit and then scales it up; on an iPhone that leaves stair-stepped edges. In this port the image is
  drawn at 1×, 2× or 3× depending on the screen size (2× on a current iPhone).
- **4× MSAA antialiasing** on those images and soft cut-out edges (*alpha to coverage*) instead of
  all-or-nothing cuts.
- **Linear filtering with mipmaps** instead of "nearest neighbour", which pixelated textures when scaled.

Gameplay does not change: the automatic test passes the same. It costs a little more GPU: measured on a PC
at an iPhone's resolution (2556×1179) with no FPS cap, the median drops from about 1300 to about 1180 FPS
(≈0.08 ms more per frame, 10%). The game runs at 60 FPS, so it should not be noticeable on a recent
iPhone; it has not been measured on a real phone.

### Rebuild bugs fixed

- **Skeletons without head, shield or weapon, and peasant women without broom or pitchfork** on iPhone.
  Those pieces are `.obj.txt` models the game reads on its own, and the rebuild's iOS export preset did not
  include them (the PC ones do). They are included now, and `exportar_ios.sh` checks the pack before it
  finishes (`herramientas/verificar_pck.py`). Sparky125's original iOS build has the same bug.
- **"Double" gallop in the main menu.** The original plays one looping gallop while the horse walks and
  stops it when it halts; the rebuild retriggered the 4 s clip every 1.4 s (and twice on start), so 3 or 4
  overlapping gallops were heard.

### Spanish

The original game ships its official translation into 9 languages besides English (300 strings each);
the rebuild only used English. The installer now extracts English and Spanish from the APK
(`assets/idiomas/`) together with the **blank** versions of the buttons and banners that carry text: for
any language other than English the original used those blank versions and drew the translated text on
top with its own font, size and colour. The port does the same (`rebuild/scripts/idioma.gd`). The
language follows the system, like the original, and can be switched in **Options**. Voices and the intro
video stay in English. None of it is committed: it all comes from each user's APK.

### Diagnostic log

`rebuild/scripts/port_diagnostico.gd` is a background module that saves everything needed to fix problems
later in the app's `Registros` folder. On the iPhone it is in the **Files app → On My iPhone → AOD Defense →
Registros**; share it from there by AirDrop or email. Nothing is sent over the internet. The 20 most recent
sessions are kept.

| File | Contents |
|---|---|
| `sesion_<date>.log` | iPhone model, iOS, GPU, screen and Hz; every error and warning with file, line and call stack; hitches (frames over 100 ms); touches and which control receives them; screen and wave changes; app sent to background; low-memory warnings from the system |
| `rendimiento_<date>.csv` | One row every 5 s: FPS, worst frame, frames below 30 FPS, memory, free system memory, video and texture memory, draw calls, nodes and units on screen |
| `diagnostico_<...>.txt` and `.png` | A screenshot and a list of everything being drawn (textures, positions, sizes). Created when each wave starts (up to 6 per session), on the first three errors and when you tap the screen with **four fingers** |
| `godot.log` | Godot's own log |

Tapping with **three fingers** shows or hides an on-screen counter (FPS, memory, draw calls). On the PC, F2
and F3 do the same as three and four fingers.

The export also makes the app's folder visible in Files, so your save game (`save.json`) shows up there
too and can be copied as a backup.

### Full screen on current iPhones

The game was designed for the iPhone 4's 3:2 screen and the rebuild kept it that way, with black bars on
the sides. In this port (`rebuild/scripts/port_pantalla.gd`) the game uses the whole usable width:

- **The battle shows more of the field** on the sides, up to the edge of the **safe area**. The strips
  level with the Dynamic Island (and the matching one on the other side) are real black bars: nothing is
  drawn there. The camera never goes past the map.
- **The HUD goes to the edges**: Ash's health, pause and troops on the left; spells on the right; the wave
  bar centred.
- **Menus** also use the full width, so the screen no longer changes size between menus and battle.
  Their 3:2 layout stays centred and the sides are filled with the same menu background, enlarged,
  blurred and darkened.
- The game rotates with the phone: it can be played with the iPhone turned either way.

On a 3:2 screen everything stays exactly as in the original.

### 120 Hz on iPhone (ProMotion)

The rebuild uses the Compatibility renderer, which draws with OpenGL ES on iOS, and Apple caps OpenGL ES
at 60 Hz on ProMotion screens: the iPhone 16 Pro log showed a flat 60 FPS. On mobile this port uses the
**Mobile renderer with Metal**, which does reach 120 Hz (Godot 4.7 already asks for 120 FPS and adds
`CADisableMinimumFrameDurationOnPhone`). The PC keeps Compatibility. I compared screenshots of both
renderers on the PC in the same scenes: they come out practically identical.

iOS drops to 60 in Low Power Mode. Game logic uses the time between frames, so it does not run faster at
120 FPS.

### Play on the PC

Open Godot 4.7.2, click **Import**, choose `instalado/rebuild/project.godot` and press **F5**.

### Put it on the iPhone

The export is done on Windows; the Mac only compiles. You don't need Godot on the Mac.

1. **On Windows**, install the Godot 4.7.2 export templates (in the editor: *Editor → Manage Export
   Templates → Download and Install*; only the iOS one is needed) and run:

   ```bash
   bash exportar_ios.sh
   ```

   It creates the `Xcode/` folder (about 420 MB) with `AoDDefense.xcodeproj`, the packed game and
   `crear_ipa.sh`. The app identifier becomes `com.port.aoddefense` (`--bundle` for another).
2. **Copy `Xcode/` to the Mac** (for example on a USB stick).
3. **On the Mac**, with Xcode installed, open Terminal in that folder and run:

   ```bash
   bash crear_ipa.sh
   ```

   It compiles unsigned and leaves `AoDDefense.ipa` (if it fails, the details are in `build.log`).
4. **Install the IPA** on the iPhone with iLoader, SideStore or AltStore, which sign it with your Apple ID.
   Keep the identifier `com.port.aoddefense`, or the iPhone will treat it as another app and won't see the
   save game.

---

## How faithful is the rebuild

I compared every generated file with the original rebuild's:

| Assets | Result |
|---|---|
| 178 OGG, 2 JPG, 13 OBJ (+13 `.obj.txt`) | **Byte-identical** (the installer checks them with SHA-256). |
| 2 TTF | Identical except for the internal modification date. |
| 230 WebP textures | Same pixels as the APK's original PNG (the rebuild saved them lossy). |
| 38 `.glb` models | Same nodes, geometry, indices, skins and matrices. Animations: exact rotation and translation with a typical error of 10⁻⁶; at most 0.12 units on the last frame of some clips. |
| 400 `unit_frames` strips | 399 practically identical (mean difference 0.9 out of 255). `vortex_book` comes out with a different framing, because the author tuned it by hand; the installer updates its entry in `data/unit_anims.json`. |
| 132 `debris` pieces | Same size and content. Slightly softer because they are drawn with bilinear filtering. In `horseback_skeleton` (Plane08/Plane16) the original repeats the same image; here each piece gets its own mesh. |
| Intro video | Re-encoded from the APK's MP4 (480×320, 30 fps): same content, not byte-identical. |
| Icons (`icon.ico`, `icon_1024.png`) | Composed from the game's logo on a black background. Similar, not identical. |

The `.aabb.json` files (bounding boxes) and the `.import` files are rebuild data, not art, and are kept from
the original rebuild.

## How it works inside

- `herramientas/oodle1.py`: Oodle1 decompressor for the `.gr2` sections. A Python port of the one in
  [opengr2](https://github.com/arves100/opengr2), itself derived from
  [nwn2mdk](https://github.com/Arbos/nwn2mdk). **MPL-2.0 license.**
- `herramientas/gr2.py`: generic Granny 2 reader (v7, 32-bit). The format describes its own types.
- `herramientas/curves.py`: decodes Granny's 13 animation curve formats and evaluates the B-splines (de Boor
  with clamped knots). Checked against the official Granny runtime sampling the author used (p99 error
  3·10⁻⁶).
- `herramientas/gr2_to_glb.py`: writes the `.glb` with the structure `rebuild/scripts/granny_actor_3d.gd`
  expects.
- `herramientas/construir_assets.py`: applies `datos/manifiesto_assets.json` (which APK file goes to each
  path and with which conversion).
- `herramientas/hornear_debris.py`: rasterizes the skeleton pieces.
- `herramientas/finalizar_horneado.py`: converts the strips baked by Godot to WebP.
- `rebuild/`: the rebuild's Godot project (commit `ea762ba` of Sparky125/aod-rebuild) without its assets and
  with my changes: `scripts/granny_actor_3d.gd` (character resolution, MSAA and edges), texture filtering
  in `main.gd`, `menus.gd` and `unit.gd`, `scripts/port_diagnostico.gd` with its settings in
  `project.godot`, `scripts/port_pantalla.gd` (widescreen, with changes in `main.gd`, `hud.gd`,
  `menus.gd`, `pause_menu.gd` and `tutorial_controller.gd`), the gallop in `menus.gd`, the Metal renderer
  on mobile and the iOS export filter in `export_presets.cfg`.

## Credits

- **[Sparky125](https://github.com/Sparky125/aod-rebuild)** and the fan rebuild contributors: the Godot
  reimplementation of the game this port is built on.
- **Backflip Studios**: the original game. **MGM**: *Army of Darkness*.
- [opengr2](https://github.com/arves100/opengr2) and [nwn2mdk](https://github.com/Arbos/nwn2mdk): the
  Oodle1 decompressor `herramientas/oodle1.py` is based on.

## Licenses

- Installer and tools: MIT (`LICENSE`), except `herramientas/oodle1.py`, which is MPL-2.0.
- `rebuild/`: MIT, © The Army of Darkness Defense: Fan Rebuild Contributors
  (`rebuild/LICENSE-rebuild.txt`). My changes to it are released under the same license.
- The game, its art, audio and video belong to their owners; that is why they are not here.
