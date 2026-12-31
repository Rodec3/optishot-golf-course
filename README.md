# OptiShot Golf — Multi-Theme Courses & Arcade Golf Games (Godot 4)

A modular 3D golf simulator built in **Godot 4 (Forward+ Vulkan)** featuring multiple visual course themes (**Realistic**, **Minecraft / Voxel**, and **Mario / Arcade**), **7 playable Golf Games** (including multiplayer **Naval Strike — Sink the Fleet**, **Car Smash — Chain Reaction**, **Golf Darts — Race to 200**, and gravity-driven **Voxel Demolition**), calibrated 240 Hz golf physics, and plug-and-play **OptiShot 2** integration.

---

## Included Courses
Press **`Esc`** (or click **`COURSES & GAMES`** in the HUD) to switch anytime—or click **`Style`** to restyle any course or mini-game live between **Realistic**, **Minecraft**, and **Mario** visuals!

1. **Granite Ridge — Ruby Course (`courses/granite_ridge_ruby.json`) — 18 Holes • Par 70**
   - Full 18-hole course modeled from the official Granite Ridge Golf Club Ruby Course scorecard, featuring all 5 selectable tee sets (**Blue 5,747**, **Blue/White 5,524**, **White 5,300**, **White/Red 4,797**, and **Red 4,649 yds**), accurate hole layouts, doglegs, ponds/creeks, bunkers, escarpment ridges, and a scrollable Front 9 / Back 9 scorecard.
2. **Pinecrest Links (`courses/pinecrest_3hole.json`) — Realistic Alpine (3 Holes)**
   - Mowed fairway/green stripes, Fresnel reflective ponds, pine & oak forests, subtle undulating greens.
3. **Blockcraft Valley (`courses/blockcraft_valley.json`) — Minecraft / Voxel (3 Holes)**
   - Terraced voxel cliffs with automatic dirt & cobblestone sides, pixelated emerald/fairway/sand blocks, square voxel lakes, blocky cube trees, and floating voxel clouds.
4. **Mushroom Kingdom Links (`courses/mushroom_kingdom_links.json`) — Mario / Arcade (3 Holes)**
   - Vibrant cel-shaded checkerboard fairways, giant glossy green Warp Pipes, spotted red & 1-UP toadstool mushrooms, tropical lagoon water, and floating golden **Sky Rings** that award bonus arcade points mid-flight.

## Included Golf Games
1. **Naval Strike — Sink the Fleet (`courses/game_naval_fleet.json`) — 1–4 Players**
   - Fire golf shots off an elevated coastal cliff into an open ocean bay to sink **5 warship classes** (Patrol Boats, Submarines, Destroyers, Heavy Cruisers, and flagship Aircraft Carriers).
   - Features deck fires & rising smoke on damaged hulls, dramatic capsizing & sinking animations, tall 3D ocean splashes on misses, live naval radar minimap, 3 harbors (**Anchor Bay**, **Moving Convoy**, **Open Sea Armada**), and configurable score limits (`300 / 500 / 800 / 1200` pts).
2. **Car Smash — Chain Reaction (`courses/game_car_smash.json`) — 1–4 Players**
   - 8 wide × 15 deep parking lot packed with 120 randomly 5-colored 3D sports coupes plus special **Power-Up Cars** (**Bomb 3×3**, **Rainbow Wild**, and **2× Gold Multiplier**) and an architectural animated roll-up **GARAGE** at the back.
   - Impacting a car triggers dramatic step-by-step 8-directional chain-reaction explosions across matching colors & power-ups, pauses 2 seconds for the smoke to clear, then opens the GARAGE door to drive in fresh cars. Configurable score limit (`250 / 500 / 1000 / 2000` pts), live color + power-up minimap radar, and 3 distance lots.
3. **Golf Darts — Race to 200 (`courses/game_dartboard.json`) — 1–4 Players**
   - Giant upright regulation 20-segment dartboard (`65 / 85 / 110 yds`) with exact Double/Triple/Bullseye scoring, sticky color-coded 3D dart pins, `3 Darts/Turn` or `1 Dart/Turn` mode, and live Race-to-200 progress bars.
4. **Voxel Demolition (`courses/game_voxel_demolition.json`)**
   - 3 high-detail destructible 3D voxel buildings (**Clocktower Keep**, **Glass Skyscraper**, and **Grand Castle Citadel** — 1,400–1,600+ beveled voxels each) with gravity support collapse, floor load buckling, center-of-mass tipping, shattering toppling chunks, and piling rubble.
5. **Target Shooting — Bullseye Challenge (`courses/game_target_range.json`)**
   - 10-shot Topgolf-style arena with **6 glowing concentric bullseye pads** (55–235 yds), **3 floating aerial sky rings**, and up to **4x combo streak multipliers**.
6. **Closest to the Pin Shootout (`courses/game_closest_to_pin.json`)**
   - 5 sequential par-3 approaches (85–195 yds) scored by exact proximity in feet to the cup.
7. **Long Drive Championship (`courses/game_long_drive.json`)**
   - 5 drives into a 55-yard tournament grid corridor with distance lines every 25 yards (150–350 yds).

---

## Quick Start & Easy Updates (Windows)
1. Install **Godot 4.3+** (Standard edition, free at [godotengine.org](https://godotengine.org)) and **Git**.
2. Clone the repo once:
   ```powershell
   git clone https://github.com/Rodec3/optishot-golf-course.git
   ```
3. Open Godot -> **Import** -> select `optishot-golf-course/project.godot` -> press **F5**.
4. Whenever updates are pushed, pull the latest changes with one command:
   ```powershell
   cd optishot-golf-course
   git pull
   ```

## Running Your OptiShot 2 Live
With the Godot game open, run the integrated OptiShot 2 USB decoder in PowerShell (automatically syncs club selection and physical Red/Green ready LEDs):

```powershell
cd optishot-golf-course
py tools\optishot_decoder.py
```

The game also listens on **UDP `9210`**, **TCP `9210`** (including GSPro Open Connect v1 JSON), and **WebSocket `9211`**. See [`docs/OPTISHOT_INTEGRATION.md`](docs/OPTISHOT_INTEGRATION.md).

## Controls
| Input | Action |
|---|---|
| `Esc` | Open / close **Courses & Games** launcher |
| `A` / `D` or `Left` / `Right` | Aim left / right |
| `Q` / `E` or `Down` / `Up` | Change club (14-club bag) |
| `Space` | Hit manual test shot (using HUD Power / Face / Path sliders) |
| `G` | Toggle 3D green-reading slope grid |
| `M` | Toggle overhead flyover camera |
| `Right-Click Drag` + `Scroll` | Orbit / zoom address camera |
| `R` | Mulligan (Course Play) |
| `Tab` | Show / hide Scorecard or Game Results |
