# Super Tunki: Land of the Sun — Development Plan

A **2D pixel-art** platformer. All art (sprites, tiles, parallax backgrounds, UI) is **generated in
2D with nano-banana** through Meshy's image tools (`text-to-image` / `image-to-image`), then cleaned
onto a real pixel grid. The engine is Swift + SpriteKit. **No 3D models and no Blender.**

This plan is based on:

- [`GAME_DESIGN.md`](GAME_DESIGN.md), four biome mock-ups and the hero and enemy bestiary sheet
  (from `TunkiPlatformer_ConceptArt_Pack.zip`, now in `Art/Concept/`)
- [`PITCH.md`](PITCH.md): the premise, Solar Meter and overworld
- the title screen (`Art/Concept/marketing/title_screen.jpg`), the box art and the world map

---

## 1. Concept Art Analysis

### 1.1 Inventory

| File (`Art/Concept/…`) | Content | Usable as |
|---|---|---|
| `characters/tunki_hero_and_enemy_bestiary.png` | Tunki idle/run/jump/glide/crest-dash frames, 9 enemies, Rock Golem boss | Pose and timing reference, *not* sprite frames |
| `biomes/world_1_jungle_cloud_forest.png` | Cloud forest, moss branches, Chavín-style temple blocks, waterfall, jaguar cub, toucan, dart frog | Mood, palette, parallax layering, generation reference |
| `biomes/world_2_mountains_andes.png` | Machu Picchu terraces, rope bridge, waterfalls, condor, llama | Same |
| `biomes/world_3_tundra_altiplano.png` | Rainbow Mountain, icy ledges, totora rafts, Lake Titicaca, alpaca, chinchilla | Same |
| `biomes/world_4_coast_desert.png` | Paracas red cliffs, Nazca monkey geoglyph, adobe ruins, crab, pelican | Same |
| `marketing/title_screen.jpg` (2000×1116) | Logo, Tunki on a temple pillar before the Inti sun disc, panorama of all four biomes | Title screen layering; **canonical Tunki** |
| Box art (portrait; add as `marketing/box_art.png`) | Tunki mid-Crest-Dash through temple blocks, condor | Crest-Dash key pose, App Store art |
| World map (add as `marketing/world_map.png`) | Geographic Peru, coast left and jungle right, node path, HUD with lives, score, Solar Meter and coins | Overworld layout and HUD |

The pack images are 1376×768 (≈16:9).

### 1.2 The concept art is AI "pseudo pixel art": a target, not production assets

- **No consistent pixel grid.** Pixel sizes vary within one image (by eye, about 3–4 screen px per
  art pixel), with anti-aliased edges, gradients and thousands of colors. nano-banana output will
  look the same way, so **every generated image goes through the pixelize step (§3.4)**. Nothing
  ships straight from the generator.
- **Target canvas: 480×270 logical pixels.** It scales by integer factors to 1080p (×4) and 4K (×8),
  and fills iPhone and iPad screens with a small aspect overscan.
- **Sprite sizes:** Tunki ≈ 24–28 px tall in a 32×32 cell. Small enemies use 24–32 px cells, large
  enemies (llama, condor, pelican) 48 px, bosses 96–160 px. Tiles are 16×16.

### 1.3 Tunki is off-model across the images. Lock the design first.

| Image | Body | Wings and tail | Crest |
|---|---|---|---|
| Bestiary frames | All orange | Orange / dark orange | Small rounded head |
| Jungle, Mountains | Orange | **Black** | Large rounded blob |
| Tundra | Orange | Black | **Fan/disc crest** with headband |
| Coast | **Black body**, orange head | Black | Rounded |
| **Title, box art, map** | Orange | Black with grey feather edging | **Large rounded crest + tied headband** (two tails) |

**Canonical design (decided 2026-12-02): the `glide_v2` Tunki, with no headband.**
- **Crest:** a very large rounded crest that sweeps forward over a small yellow beak. It is the
  dominant shape of the silhouette.
- **Eye:** white with a small black pupil. **Never an all-black eye.**
- **Colors:** one bright uniform orange, orange wing coverts, black flight feathers and a black tail.
- **To avoid:** the earlier v3 look reads as a "red pigeon".

The design reference is `Art/Refs/tunki/tunki_design_glide_v2.png`, and the model sheet is
`Art/Gen/tunki/model_sheet_v4.png`. Generate each clip from **single-figure crops** (whole-sheet
references make the generator copy the sheet's poses). Use the bestiary strips for **pose and
timing**.

**Sprite scale (deferred):** the target is still a small grid like the bestiary's, with Tunki about
28 px tall in a 40×40 cell. Pixelizing is **on hold for now** by decision; work continues on the
full-resolution generated art. A first test at that scale is in `Art/Sprites/tunki/v3_32px/`
(`Tools/SpritePipeline/pixelize.swift`). It showed that generated images carry about 10 source
pixels per sprite pixel, and that legs and feet break up at that size.

### 1.4 Gaps and inconsistencies to fix in pre-production

- **Missing art:** Toucan (only in the W1 scene), Rolling Pebbles (*Piedritas*), Grumpy Alpaca (only
  in the W3 scene), Frost Viscacha, Sand Viper with clay pots, bosses *Amaru*, *Q'ente de Hielo* and
  *El Guardián de Nazca*. Also every power-up (Rocoto, Golden Quinoa Feather), Golden Tumi, the four
  Sun Disc fragments, and the hazards (spike traps, dart totems, quicksand, updrafts, water lilies,
  waterwheel lifts, shadow-vines, ice barriers).
- **Bestiary errors:** two "GLIDE" rows. "Jaguar Colen" is a typo and duplicates the Jaguar Cub as a
  different cat. "Rock Golem" is presumably *Apu Rumi*.
- **Variant drift:** the dart frog is blue in the scene and yellow in the bestiary. Use both on
  purpose: yellow normally, blue glow when invulnerable.
- **Geographic authenticity** (the pitch sells a real east-to-west transect):
  - The W4 saguaro cacti (also on the title screen and map) are North American. Replace them with
    *huarango* trees, *Neoraimondia* or *Armatocereus* columnar cacti and *Tillandsia*.
  - Totora rafts should have the curled prows of Uros reed boats.
  - Rainbow Mountain's strata are red, ochre, turquoise and lavender, not candy pastels.
- **HUD and identity:** the four biome HUDs differ and all say "WORLD 1-1". The WORLD/TIME/coins
  layout and the brick blocks in W2 echo a well-known franchise. Use the world-map HUD (§1.5) as the
  base, plus original Andean block language (carved ashlar, adobe, reed bundles).

### 1.5 Title screen, box art and world map

**Title screen:** the strongest piece. It's already composed in depth layers (sky and clouds →
biome panorama → mist → pillar and Tunki → foreground flora), so it maps directly onto the
parallax system (§4.5). The logo is AI-rendered. Rebuild it as clean pixel lettering so it stays
crisp and can be localized ("Tierra del Sol").

**World map:**
- The geography is correct: Pacific on the left (west), Amazon on the right (east). Tunki travels
  right to left on the map. Keep it.
- The **path order doesn't follow the worlds.** From W1 it goes through W2 into W4's boss node,
  then up to W3. Re-route it W1 → W2 → W3 (Titicaca, Rainbow Mountain, snow peaks) → W4, ending at
  the eclipse temple.
- "WORLD 4: COASTAL DESERT" appears **twice**, and the "WORLD 3" label sits over the snow peaks on
  the W4 side.
- Nodes read as green = level and red = boss. Also add bonus nodes (Golden Tumi unlocks), define the
  fire-icon node (Rocoto bonus?), and add the final eclipse temple.
- The shelled creature on the path isn't in the GDD and reads close to a famous franchise enemy.
  Replace it with an original map wanderer (e.g. a *quirquincho* armadillo or viscacha).
- The map HUD (lives, score, 4-segment Solar Meter, coins) is the first original-feeling HUD in the
  set. Adopt it.

**Box art:** good for the App Store and marketing. Two blockers before any public use:
- The **"Official Gamendo Seal"** imitates a real platform holder's trademark seal. Remove it from
  anything published.
- "INTI GAMES" appears on the title and the box. Confirm it's the studio's real name and run a
  trademark check, because similar game-company names exist.

---

## 2. Art Direction Lock (before spending credits)

1. **Master palette:** 48 colors. Each world gets a 24–32 color sub-palette. Characters share a
   fixed 16-color actor ramp set so they read against every biome. Store as `Art/Palettes/*.hex`.
   nano-banana can't hold an exact palette, so **the palette is enforced in post (§3.4), not in the
   prompt**. Also save each palette as a swatch PNG and pass it as a reference image to steer the
   generator toward it.
2. **Lighting convention:** key light from top-left, 3 shade steps plus 1 highlight. Characters get a
   1 px darkest-ramp selective outline. Backgrounds have no outlines.
3. **Facing:** all sprites face right. The engine flips `xScale`, so never generate the left-facing
   version.
4. **Canonical model sheet** for every character, approved before any animation is generated
   (§3.3 step 2). It becomes reference image #1 for every later generation of that character.
5. **Prompt style block** (shared prefix for every request), for example: *"16-bit SNES-era pixel
   art, crisp hard-edged pixels, no anti-aliasing, no gradients, no dithering noise, limited palette,
   1-pixel dark outline, side view facing right, flat solid magenta #FF00FF background, no text, no
   UI, no shadows on background."*

---

## 3. 2D Sprite Pipeline: nano-banana → SpritePipeline → SpriteKit Atlases

### 3.1 The main risk and how the pipeline handles it

Image models redraw the character slightly differently in every call: crest size, headband,
feather count, proportions. In an animation that shows up as **jitter**. Mitigations, in order of
impact:

1. **Generate a whole cycle in one image** (a horizontal strip of N frames). A model is much more
   consistent *within* one image than *across* calls.
2. **Always pass the approved model sheet as reference #1** (`image-to-image` takes 1–5 references),
   plus the palette swatch, plus a pose guide when needed.
3. **Fewer, stronger frames, SNES-style:** 4-frame idle, 6-frame run, 3–4-frame glide. Fewer frames
   means less drift and less cleanup.
4. **Pose guides** for hard clips (glide, crest-dash, spin): a rough silhouette or stick-pose strip
   sketched in Aseprite in about 10 minutes, passed as a reference so the model follows the timing.
5. **Automated alignment and jitter report** after pixelizing (§3.4), then **regenerate only the
   bad frames** with their neighbours as references.
6. **Hand polish in Aseprite** as the final pass. Budget **30–50% of frames** for touch-ups: eyes,
   crest outline, headband tails, wing feather count.
7. **Avoid regenerating where the engine can do it:** palette-swap shader for Rocoto (gold
   plumage) and the damage flash, `xScale` flip for facing, and SpriteKit cutout animation for large
   bosses (§3.5).

### 3.2 Choosing the nano-banana model (Meshy prices per image)

| Model | Credits | Use for |
|---|---|---|
| `nano-banana-pro` | 9 | Canonical model sheets, boss key art, tileset masters, logo: wherever fidelity and prompt-following matter most |
| `nano-banana-2` | 6 | Animation strips, enemies, parallax plates: the default workhorse |
| `nano-banana-2-1` | 4 | Frame fixes and variations from an approved image |
| `nano-banana-2-lite` / `nano-banana` | 3 | Cheap drafts and prompt exploration before committing |

The M1 spike runs **the same Tunki run-cycle prompt on `pro` and `2`** and compares them after
pixelizing. The cheaper model becomes the default for strips if the results hold up.

### 3.3 Pipeline stages

```
concept crop ─▶ model sheet (nano-banana-pro, image-to-image) ─▶ human approval
            ─▶ animation strips (nano-banana-2, refs: sheet + palette + pose guide) ─▶ approval
            ─▶ SpritePipeline: key ▸ slice ▸ pixelize ▸ quantize ▸ outline ▸ align ▸ jitter report
            ─▶ regenerate flagged frames ─▶ Aseprite polish ─▶ pack (.spriteatlas + .anim.json)
```

| # | Stage | Tool | Details |
|---|---|---|---|
| 1 | Reference crops | `SpritePipeline crop` | Cut Tunki from the title screen and box art, and enemies from the bestiary and biome scenes. Saved under `Art/Refs/`. |
| 2 | Model sheet | Meshy `image-to-image`, `nano-banana-pro`, refs = crops (+ palette swatch) | Prompt: style block + "character sheet: side idle pose, front view, back view, wings-spread pose, same character, same scale". Iterate until approved; this image is the character's **source of truth**. |
| 3 | Animation strips | `image-to-image`, `nano-banana-2`, refs = [model sheet, palette swatch, pose guide?], `aspect_ratio: 16:9` | One clip per request: "N-frame <clip> animation, horizontal sprite strip, frames evenly spaced in equal cells, identical scale, feet on the same baseline". Background is flat magenta (more reliable to key than `remove_background`'s soft alpha; test both in M1). |
| 4 | Pixelize and clean | `SpritePipeline pixelize` (Swift CLI, §3.4) | Turns the strip into grid-true, palette-locked frames with a stable anchor. |
| 5 | Frame QA | `SpritePipeline report` | Onion-skin GIF and contact sheet, plus a per-frame jitter score. Flagged frames are regenerated with `nano-banana-2-1`, using the neighbouring frames as references. |
| 6 | Polish | Aseprite | Hand fixes saved as `*.polish.png` overrides. Re-running the pipeline never overwrites them. |
| 7 | Pack | `SpritePipeline pack` | `Characters/Tunki.spriteatlas` in the asset catalog plus `tunki.anim.json` (fps, loop, per-frame events, hitboxes and hurtboxes, anchor). |

Every Meshy task ID, prompt, model and reference list is logged in `Art/Gen/<asset>/<clip>.gen.json`,
so any image can be traced and regenerated.

### 3.4 `SpritePipeline` (Swift CLI, CoreGraphics + Accelerate)

1. **Key:** magenta chroma key with tolerance. Hard alpha only (0 or 255), and despill the edge
   pixels.
2. **Slice:** split the strip into frames by connected components (fallback: equal grid cells).
   Merge small fragments like detached headband tails into the nearest frame.
3. **Detect the pseudo-pixel size** from the run-length histogram of the image (typically 4–8 px),
   then **mode-downsample**: each block takes its most common color, never an average, so no new
   colors are invented.
4. **Fit to the target cell** (e.g. Tunki body height 26 px within 32×32) with nearest-neighbour
   scaling only.
5. **Quantize** to the actor or world palette (perceptual OKLab distance), with no dithering for
   characters.
6. **Clean up:** remove orphan pixels, rebuild a consistent 1 px selective outline, fill holes.
7. **Align:** anchor every frame on the feet baseline and the body's horizontal centre of mass
   (crest and tails excluded), which removes most positional jitter.
8. **Report:** per-frame silhouette-area delta, color count and anchor drift, flagged when above
   thresholds.

The same tool also pixelizes tiles and parallax plates (with world palettes, dithering optional for
skies). Golden-image tests cover each step.

### 3.5 Asset list and animation spec

**Tunki (hero, 32×32 cell)**

| Clip | Frames | FPS | Loop | Notes |
|---|---|---|---|---|
| idle | 4 | 6 | ✔ | Breath and crest bob, headband tails sway |
| run | 6 | 12 | ✔ | Pose guide from bestiary RUN row |
| jump_rise / apex / fall | 1 / 1 / 2 | 10 | – | Generated as one 4-frame "jump arc" strip |
| land | 2 | 12 | – | Squash |
| flutter_glide | 4 | 10 | ✔ | Wings spread, black-and-orange, tails streaming |
| crest_dash | 3 | 14 | – | Box-art pose; streak and speed lines are a separate VFX sprite |
| spin_tail (Quinoa Feather) | 4 | 14 | – | |
| throw_fireball (Rocoto) | 3 | 12 | – | Gold palette via shader |
| hurt / death | 2 / 4 | 10 | – | |
| swing (liana) | 4 | 8 | ✔ | |
| map_walk (overworld) | 2 per direction | 6 | ✔ | 16–24 px map sprite, as on the world map |

**Enemies (12):** a model sheet plus 2–4 strips each.

| World | Enemy | Cell | Clips |
|---|---|---|---|
| 1 | Poison Dart Frog | 24 | idle, hop, glow (palette-swap shader) |
| 1 | Jaguar Cub | 32×24 | prowl, crouch, pounce, stunned |
| 1 | Toucan | 32 | perch, fly, bounced |
| 2 | Charging Llama | 48 | idle, charge, spit, stunned |
| 2 | Andean Condor | 48×32 | soar, flap |
| 2 | Piedritas | 16 | roll (one frame rotated in 90° steps, plus 2 squash frames) |
| 3 | Grumpy Alpaca | 40 | walk, wool-puff, stunned |
| 3 | Snow Chinchilla | 24 | hop, land |
| 3 | Frost Viscacha | 24 | idle, throw |
| 4 | Coastal Crab | 24×16 | scuttle |
| 4 | Diving Pelican | 40 | glide, dive, recover |
| 4 | Sand Viper | 32 | hide-in-pot, strike, retreat |

**Bosses: cutout animation.** Large bosses are generated as **separate part sprites** on one sheet
and animated in SpriteKit (`SKAction`, procedural motion). Smooth motion at large sizes costs no
extra frames and avoids drift.

| Boss | Approach |
|---|---|
| *Amaru* (feathered serpent) | Head (3 expressions) + body segment + tail sprites; procedural sine-chain through pillars |
| *Apu Rumi* (stone golem) | Torso, head, arms and fists as separate stone blocks; turquoise core glow shader; crumble = parts physics |
| *Q'ente de Hielo* (hummingbird) | Full frame strips (64 px: hover 4, dart 2, cast 3); ice-shard VFX |
| *El Guardián de Nazca* | Line-art geoglyph condor; "draw-on" reveal shader over a glyph mask, sand glow; no frame animation |

**Items, props and hazards:** Inti coin (6-frame spin), Golden Tumi, Rocoto, Quinoa Feather, the 4
Sun Disc fragments, water lily (squash), dart totem, waterwheel, totora raft, rope bridge planks,
clay pot, cracked adobe and ashlar blocks (shatter pieces), shadow-vines (3 burn frames), ice
barrier (3 melt frames), torch.

**Tiles:** for each world, a `nano-banana-pro` "16×16 tile set sheet" (ground top, fill, edges,
corners, slopes, one-way platform, decor) with the world mock-up as reference, then pixelized and
grid-sliced. **Seams are fixed by hand**: AI won't produce perfectly tiling edges. Build a compact
16-tile set and let LDtk auto-layer rules place it, instead of drawing a full 47-tile blob set.

**UI:** logo (from the title crop, then hand-cleaned), HUD frame and icons (from the world-map HUD),
a pixel font (draw one or license one, never generated), "Press Start / Tap to Start", menus.

### 3.6 Credit budget (rough)

| Item | Images | Credits each | Total |
|---|---|---|---|
| Model sheets (Tunki, 12 enemies, 4 bosses) × ~3 iterations | ~51 | 9 | ~460 |
| Tunki strips: 12 clips × ~3 | ~36 | 6 | ~220 |
| Enemy strips: ~38 clips × ~2.5 | ~95 | 6 | ~570 |
| Boss part sheets and strips | ~25 | 6–9 | ~200 |
| Tilesets: 4 worlds × ~4 sheets × ~3 | ~48 | 9 | ~430 |
| Parallax plates: ~40 layers (4 worlds + title + map) × ~2.5 | ~100 | 6 | ~600 |
| Items, props, VFX, UI × ~2 | ~70 | 6 | ~420 |
| Frame fixes and regenerations | ~150 | 4 | ~600 |
| **Total** | | | **~3,500** |

Drafting prompts on the 3-credit models first can cut this by about a third. Every batch is
confirmed before it runs. **M1 spike: ~150 credits.**

---

## 4. Parallax Backgrounds

### 4.1 Layer model

Each level has a stack of layers. Each layer moves at a fraction (`factor`) of the camera's
motion: background layers move slower, foreground occluders faster.

| z | Layer | factor x / y | Content | Behavior |
|---|---|---|---|---|
| -100 | Sky | 0 / 0 | Vertical gradient | Static, or slow color tween for time of day / eclipse |
| -90 | Celestial | 0.02 / 0.01 | Sun, Inti disc, moon | Tiny drift |
| -80 | Far clouds | 0.05 / 0.02 | Soft cloud bank | **Auto-drift** (+4 px/s), wraps |
| -70 | Far mountains | 0.10 / 0.05 | Peaks, haze-tinted | Wraps |
| -60 | Mist band | 0.15 / 0.06 | Horizontal fog strip | Auto-drift, alpha 0.6 |
| -50 | Mid mountains / landmarks | 0.25 / 0.12 | Terraces, Rainbow Mountain, cliffs | Wraps (seamless strip) |
| -40 | Near clouds | 0.30 / 0.15 | Smaller clouds | Auto-drift (+10 px/s) |
| -30 | Far forest / canopy | 0.40 / 0.25 | Tree-line silhouettes | Wraps |
| -20 | Mid trees / ruins | 0.60 / 0.45 | Trunks, vines, ruins, cacti | Individually placed sprites |
| -10 | Ambient particles (back) | 0.70 | Fireflies, snow, dust | `SKEmitterNode` |
| 0 | **Gameplay** (tiles, actors) | 1.0 | | |
| +10 | Ambient particles (front) | 1.1 | Bigger flakes and leaves | `SKEmitterNode` |
| +20 | Foreground occluders | 1.3 / 1.2 | Ferns, leaves, icicles, reeds, cacti | Sparse; fade to 35% alpha when overlapping Tunki |

Rules:

- **Atmospheric perspective:** the farther the layer, the lower its contrast and the closer it
  blends to the sky color. Bake this into the plates, plus an optional `fogTint` uniform for mood
  (dawn, storm, eclipse).
- **Vertical factors** are about half the horizontal ones and clamped, so tall levels never show the
  art's bottom edge.
- **Foreground never hides hazards.** Occluders sit only over safe ground.
- **Readability:** the gameplay layer carries the highest saturation and contrast. Check every
  level in grayscale.

### 4.2 Per-world layer recipes

**World 1, Selva Alta:** teal-haze sky → misty cloud-forest ridges → drifting mist band → far
canopy silhouettes → giant trunks with **hanging lianas and moss** (vine-sway shader) → temple ruin
pillars → back fireflies → gameplay → foreground ferns, orchids and bromeliads. Animated waterfall
strip with a spray emitter.

**World 2, Cordillera:** pale sky → snow peaks → clouds threading valleys → Huayna Picchu-style peak
and terrace fields → animated waterfalls → **canyon cloud sea** under rope bridges (sells the height)
→ ruins and arches → foreground bromeliads. Distant condor silhouettes on long loops foreshadow the
enemy.

**World 3, Altiplano:** cold bright sky → high cirrus (drift) → snow peaks → **Rainbow Mountain
strata** → **Lake Titicaca** with palette-cycled shimmer, reed islands and Uros boats → *ichu* grass
→ **two-depth snowfall** → foreground icicles. Blizzard gusts drive the front snow emitter and a
streak overlay, synced to the gameplay wind force.

**World 4, Costa:** hot gradient sky with sun glare → cirrus streaks → **Pacific Ocean** (animated
wave rows) → **Paracas red cliffs** → **dunes with the Nazca geoglyph** (glows to foreshadow the
boss) → huarango trees and columnar cacti → dust particles → gameplay → foreground *Tillandsia*.
**Heat-haze shader** on far layers only. The eclipse-temple finale darkens the sky gradient and
sun layer progressively.

### 4.3 Producing parallax art with nano-banana

1. **Decompose** each biome mock-up into its layers as a guide.
2. **Generate one plate per layer** with `image-to-image` (`nano-banana-2`, `aspect_ratio: 16:9`),
   using the biome mock-up and world palette swatch as references. Prompt: style block +
   "<layer content> only, flat side-view band, horizontally tileable, everything else flat magenta".
3. **Pixelize** with `SpritePipeline` (nearest to the 480-wide grid, world sub-palette, optional
   ordered dithering for skies).
4. **Make strips seamless** with `SpritePipeline wrapfix` (offset by half the width, then cross-blend
   the seam on the pixel grid), plus a manual pass in Aseprite. Slow layers are 480 px wide, faster
   ones 960 px.
5. **Mid-layer objects** (trees, ruins, cacti, arches) are generated as individual sprites in a
   darker, hazier palette and placed per level for variety.
6. Layer height covers the camera's vertical travel × `factor y`, plus a margin.

### 4.4 SpriteKit implementation

Data-driven per level (`Levels/w1_l1.parallax.json`):

```json
{ "layers": [
  { "texture": "w1_sky", "factor": [0, 0], "z": -100 },
  { "texture": "w1_clouds_far", "factor": [0.05, 0.02], "wrap": true, "drift": 4, "z": -80 },
  { "texture": "w1_ridges", "factor": [0.10, 0.05], "wrap": true, "y": 40, "z": -70 },
  { "texture": "w1_mist", "factor": [0.15, 0.06], "wrap": true, "drift": 6, "alpha": 0.6, "z": -60 },
  { "texture": "w1_canopy_far", "factor": [0.40, 0.25], "wrap": true, "z": -30 },
  { "emitter": "Fireflies", "factor": [0.70, 0.70], "z": -10 },
  { "texture": "w1_ferns_fg", "factor": [1.30, 1.20], "occluder": true, "z": 20 }
]}
```

```swift
final class ParallaxLayer: SKNode {
    let factor: CGVector
    let drift: CGFloat                 // px/s, independent of the camera (clouds, mist)
    private let tileWidth: CGFloat     // 0 = no wrap
    private var driftOffset: CGFloat = 0

    func update(camera: CGPoint, dt: TimeInterval) {
        driftOffset += drift * dt
        var x = camera.x * (1 - factor.dx) + driftOffset   // fraction of the camera motion
        let y = camera.y * (1 - factor.dy)
        if tileWidth > 0 {                                 // keep 2–3 copies around the camera
            x = camera.x - (camera.x - x).truncatingRemainder(dividingBy: tileWidth)
        }
        position = CGPoint(x: x.rounded(), y: y.rounded())  // pixel snap: no shimmer
    }
}
```

- `ParallaxSystem` runs after the camera update and lives under the world node, not the camera.
- **Pixel snapping:** round to whole logical pixels. If slow layers step visibly on 120 Hz
  ProMotion, render at 2× internal (960×540) and snap to half pixels.
- `filteringMode = .nearest`, one atlas per world, `ignoresSiblingOrder = true` with explicit `z`.
  About 15–25 nodes per level, cheap on every supported device.
- **Zones** crossfade between parallax profiles over 0.5 s (e.g. jungle exterior → dark temple
  interior).
- **Shaders (`SKShader`):** vine sway, water shimmer (palette cycle), heat haze, fog tint. One texture
  lookup plus math, no branches.
- **Reduce Motion** (`UIAccessibility.isReduceMotionEnabled` or a settings toggle) flattens the
  factors and disables drift, heat haze and tilt parallax.

### 4.5 Title screen and world-map parallax

**Title screen** (rebuilt from `title_screen.jpg` as ~10 layers):
sky gradient → two cloud bands (drift) → **Inti sun disc** behind Tunki (slow rotation, about one
turn a minute, plus a glow-pulse shader and light rays) → far biome panorama → Machu Picchu and
Rainbow Mountain mid layer → mist bands (drift) → temple pillar and **Tunki idle animation**
(headband tails flutter) → foreground flora left and right → fireflies → logo (shine-sweep shader)
→ blinking "PRESS START" ("TAP TO START" on touch).
- **Motion:** a 4 s intro pan from the jungle side to centre, then gentle idle drift. Tilt parallax
  from CoreMotion on iPhone/iPad and pointer-position parallax on Mac, both off under Reduce Motion.

**World map:**
- The map is a large layered image (base terrain plus an animated layer for water, waterfalls and
  boats).
- A **cloud-shadow layer** drifts over the terrain, and a sparse **foreground cloud layer**
  (factor 1.1) passes above it for depth.
- The camera follows Tunki between nodes.

---

## 5. Engine: Swift 6 + SpriteKit

### 5.1 Project layout

```
Super-Tunki/
├─ TunkiGame.xcodeproj            iOS / iPadOS / macOS (+ tvOS) app targets
├─ Packages/
│  ├─ TunkiEngine/                SwiftPM: core engine (no UIKit/AppKit)
│  │  ├─ Core/        GameLoop (fixed step), Time, Random, Math
│  │  ├─ ECS/         GKEntity/GKComponent wrappers, systems
│  │  ├─ Physics/     AABB kinematic controller, tile collision, slopes, one-way
│  │  ├─ World/       LDtk loader, TileMap, Triggers, Zones
│  │  ├─ Render/      SpriteAnimator, Parallax, Lighting (darkness mask), Shaders, Camera
│  │  ├─ Input/       GameController, keyboard, touch overlay → InputState
│  │  ├─ Audio/       AVAudioEngine music + SFX pools
│  │  └─ Save/        Codable profiles, optional iCloud
│  ├─ TunkiGameplay/              Player, Solar Meter, enemies, bosses, power-ups, HUD, Overworld
│  └─ SpritePipeline/             Swift CLI: crop, pixelize, quantize, outline, align, report, wrapfix, pack
├─ Art/
│  ├─ Concept/  Refs/  Palettes/  Gen/ (Meshy task logs + raw outputs)  Source/ (*.aseprite, *.polish.png)
├─ Levels/      (*.ldtk, *.parallax.json, overworld.json)
└─ docs/
```

### 5.2 Key engine decisions

| Topic | Decision | Why |
|---|---|---|
| Player physics | **Custom kinematic AABB** against the tile grid, not `SKPhysicsBody` | Platformer feel needs deterministic, frame-exact control. SpriteKit physics only for debris. |
| Timestep | Fixed 120 Hz simulation, interpolated rendering | Same feel on 60/120 Hz displays; replay-safe |
| Entities | GameplayKit `GKEntity` + `GKComponent`; `GKStateMachine` for player and boss states | Built in, testable |
| Levels | **LDtk** → JSON → `Codable` loader → `SKTileMapNode` chunks + entity spawns | Free, strong auto-tile rules (fewer tiles to generate) |
| Animation | `SpriteAnimator` reads `*.anim.json` (fps, loop, events, hitboxes) | Pipeline output drives the hitboxes |
| Rendering | 480×270 scene, `.aspectFill` with safe-area overscan, `.nearest` filtering | Pixel-perfect integer scaling |
| Camera | `SKCameraNode` with dead-zone, look-ahead, ground lock, arena clamps, shake | Standard platformer camera |
| Input | `GCController` (+ `GCVirtualController` on iOS), keyboard on Mac, rebinding | Pads work out of the box |
| Concurrency | Swift 6 strict concurrency; simulation on `@MainActor` | SpriteKit is main-thread |

### 5.3 Movement feel (Tunki)

- **Jumping:** variable height (velocity is cut when the button is released), 6 frames of grace
  after leaving a ledge, a jump pressed up to 6 frames early still counts, and lighter gravity near
  the apex.
- **Flutter Glide:** hold jump while falling. Fall speed is capped at about 25%, with slight drift.
- **Crest-Dash:** a 0.18 s burst with a cooldown. It breaks cracked blocks and stuns armored
  enemies.
- **Forgiveness:** corner nudging, and a stomp bounce that goes higher when jump is held.
- All tunables live in a hot-reloadable `MovementTuning.json`.

### 5.4 Solar Meter, Sun Disc and darkness (from the pitch)

- **`SolarMeterComponent`** (0–100, the 4-segment HUD bar from the world map):
  - Each Inti coin adds charge.
  - At full segments, Crest-Dash becomes **Solar Dash**: it burns shadow-vines, melts ice barriers
    and flares light.
  - The meter drains on use.
- **Sun Disc fragments:** one per world boss, shown on the HUD and the overworld. Collecting all
  four opens the eclipse temple.
- **Dark temple interiors** use a darkness-mask overlay: a full-screen sprite with an `SKShader`
  that cuts light circles (up to about 8 light uniforms: Tunki's crest, torches, Solar Dash flashes).
  - The crest's light radius scales with the meter.
  - Falloff is quantized into 3–4 bands so the result stays pixel-art.
  - Not `SKLightNode`: its smooth per-pixel lighting needs normal maps, which a generated-2D
    pipeline doesn't produce.
- **Shadow-vines and ice barriers** are tile entities with HP and 3-frame destroy animations.

### 5.5 Overworld

- `OverworldScene` loads `Levels/overworld.json`:
  - nodes: `id`, position, type (`level`, `boss`, `bonus`, `temple`), `world`, unlock rule
  - edges: polyline paths between nodes
- Tunki's map sprite walks along the edges with the d-pad or a tap. Newly unlocked paths reveal
  dot by dot.
- Entering a level uses a sun-iris wipe transition. Progress is saved per node (cleared, Tumi
  count).
- The node graph follows the corrected route W1 → W2 → W3 → W4 → eclipse temple (§1.5).

### 5.6 Tests

- `swift-testing` covers collision, slopes, one-way platforms, ledge grace and early-jump timing,
  the Solar Meter rules, overworld unlock logic and the anim-manifest parser.
- Deterministic input-replay tests on fixture levels.
- `SpritePipeline` golden-image tests for each processing step.

---

## 6. Milestones

| Milestone | Scope | Exit criteria |
|---|---|---|
| **M0 · Setup** (1 wk) | Xcode project + packages, CI (`xcodebuild test`), palettes and swatches, prompt style block, `SpritePipeline` key/slice/pixelize/quantize | Pipeline turns a sample image into a grid-true sprite |
| **M1 · Art spike** (1–2 wk) | Tunki model sheet → idle, run, glide, crest-dash strips, A/B testing `nano-banana-pro` vs `nano-banana-2` → pixelize, align, polish → in-engine on a grey-box level. W1 parallax stack (4 plates). | **Go/no-go on generated-2D quality and jitter**; hours of hand polish per clip measured; ~150 credits |
| **M2 · Engine core** (3 wk) | Kinematic controller, full moveset, Solar Meter, camera, LDtk, input, `SpriteAnimator`, `ParallaxSystem`, darkness mask, HUD v1 | Grey-box level that feels good at 60/120 Hz; replay tests pass |
| **M3 · World 1 vertical slice** (4 wk) | W1 tiles and full parallax, frog, jaguar cub, toucan, hazards, shadow-vines, dark temple section, *Amaru*, **title screen**, overworld (W1 portion), audio | Title → map → level → boss on TestFlight |
| **M4 · Worlds 2–4** (8–10 wk) | Enemies, hazards, parallax and bosses per world; Rocoto and Quinoa Feather; full map; eclipse temple | All four worlds playable start to finish |
| **M5 · Polish & ship** (4 wk) | Menus, save, settings (Reduce Motion, remapping), Game Center, performance, localization (es/en/qu) | App Store submission |

---

## 7. Open Decisions

1. **Canonical Tunki.** Recommended: the title-screen and box-art Tunki with the headband (§1.3).
2. **Coins.** The GDD says 100 coins = extra life; the pitch says coins charge the Solar Meter.
   Proposal: both. Every coin charges the meter *and* counts toward the 1-up.
3. **What melts ice.** GDD: Rocoto fireballs. Pitch: Solar Crest-Dash. Proposal: Solar Dash
   melts **ice barriers** (route gates); Rocoto melts **ice blocks** and freezes nothing.
4. **Studio name and box art:** confirm "INTI GAMES" and remove the imitation seal before any
   public use.
5. **Platforms:** iOS/iPadOS + macOS first; tvOS is cheap with the same SpriteKit code.
