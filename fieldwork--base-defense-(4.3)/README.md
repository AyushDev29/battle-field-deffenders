# Fieldwork: Base Defense (Godot)

This is the native 3D project. Open this folder in Godot 4.3 or newer and press **F5** to run it.

## Current playable loop

1. Start with the HQ. All six structure cards are free in this prototype. Place any mix of walls, a gate, turrets, a sniper tower, barracks, and generators.
2. Barracks automatically recruit one squad of three defenders. Click **Start Raid Prep**, use **Deployment Tool** to set a squad position, then choose **Play as Commander**. You can start without troops.
3. Use WASD and mouse look in first person. Hold right mouse to aim, left click or hold fire to shoot, hold Shift to sprint, and press Space to jump. Press C to order your squad toward the crosshair. Choose a numbered Barracks squad in the selector before using the deployment tool; only that squad moves. Click the large stepped wall to place that squad on its firing deck. G toggles the nearest gate while in command view.
4. The first raid lasts at least 60 seconds and sends 24 enemies; later raids last longer and bring larger groups. Enemy waves include runners, raiders, and heavy breachers. They route around rotated building footprints, attack soldiers, defenses, and HQ, and get stronger each wave. Soldiers and enemies now show health after being hit, flash on damage, and use visibly layered uniforms and tactical gear. The buildable field is larger and both enemy and squad movement route around structures. Enemies carry rifles and shoot defenders when they have a clear line of sight. Turrets and sniper towers fire visible projectiles automatically when they can see an enemy. If the HQ reaches zero health, the raid ends.

Use the on-screen **Rotate 90°** button or Q to rotate selected structures through four directions before placement. Pieces can touch edge-to-edge; placement still rejects real overlaps and map-edge placements. The project opens fullscreen; F11 toggles fullscreen/windowed mode. Esc returns to the command view during a raid; the raid keeps running and **Resume Soldier** returns to the field. Rifle, radio, construction, and defense sounds are generated locally in the project, so no paid asset pack is needed.

## Engine and reference material

The scene and gameplay code here are original. The open-source [Godot Open RTS project](https://github.com/lampe-games/godot-open-rts) was reviewed as a project-structure reference. Godot's official [3D navigation guide](https://docs.godotengine.org/en/stable/tutorials/navigation/navigation_introduction_3d.html) informed the pathing approach; this prototype uses a small grid A* route recalculated for each enemy, which is a better fit for its orthogonal build grid than a baked navmesh.

The characters, structures, camo textures, walking/recoil animation, muzzle flashes, and sound effects are original and built locally from Godot primitives and procedural resources. No paid asset packs or trial license are required.



