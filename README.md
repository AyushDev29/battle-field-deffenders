# Fieldwork: Base Defense

A desktop 3D base-building and wave-defense prototype made with Godot 4.8.

## Install and run

1. Install **Godot Engine 4.8 Standard** for your operating system. The .NET build is not needed.
2. Download or clone this repository, then extract it if you downloaded a ZIP.
3. In Godot, choose **Import** (or **Scan**), browse to the `fieldwork-main` folder, and select `project.godot`.
4. Open the project and press **F6** to run the current game scene, or **F5** to run the project.
5. If Godot asks to import assets, wait for the import to finish before starting the game.

## Controls

### Build and deployment

- Select a structure card, then click the ground to place it.
- **Q** or **Rotate 90°** rotates the selected structure.
- Select **Eraser** or press **X**, then point at a placed structure and click to remove it and refund its build cost. The HQ cannot be removed.
- Use **Deployment Tool** to assign the selected squad to the ground or a stepped wall.
- Choose **Rifleman** or **Sniper** before recruiting a squad.
- Click **Start Raid Prep**, then **Play as Commander** to begin.
- In command or spectator view: **WASD** moves the camera, right mouse drag rotates, middle mouse drag pans, and the wheel zooms.
- **F11** switches between fullscreen and windowed mode.

### Combat

- **WASD** move, **Shift** sprint, **Space** jump.
- Mouse moves the view; hold **right mouse** to aim and click or hold **left mouse** to fire.
- Mouse wheel switches weapon; **R** reload; **F** throws a grenade.
- **C** opens squad orders. Select a squad and order, then click the map to confirm. **Z** attack, **X** defend, **B** follow, **N** hold, **M** retreat, **Tab** selects the next squad, and **C** closes the panel.
- **Esc** returns to the base command view while the raid continues.

## Gameplay

Build your base, recruit three-soldier squads, assign defenders, and survive endless waves. Ordinary raiders arrive in pairs starting in wave 2. Tanks start in wave 4 and helicopters in wave 5. Enemies grow stronger as waves advance. Each enemy kill rewards 30 points for a player kill or 10 for a friendly soldier or defense kill. Clearing waves also grants an increasing cash reward; generators add income. Destroyed HQ means defeat.

## Project details

- Engine: Godot 4.8 Standard
- Main scene: `scenes/game.tscn`
- No extra plugins or paid assets are required. Included third-party asset terms are in `assets/kenney/LICENSE.txt`; model credits are in `assets/models/ASSET_ATTRIBUTION.md`.

## Troubleshooting

- **Project doesn’t appear in Godot:** choose **Import** and select `project.godot` in this folder.
- **Pink or missing assets after opening:** allow the first import to finish, then restart the project.
- **Low frame rate or high laptop fan noise:** lower the game window resolution, close other 3D applications, and avoid keeping very large enemy groups active at once.
