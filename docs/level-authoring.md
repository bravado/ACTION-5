# Level authoring: GridMap, imported scenes and modular geometry

ACTION-5 does **not** define a mandatory geometry format. A level is an
ordinary Godot `Node3D` / `PackedScene`. Compose GridMaps, inherited or
wrapped glTF/GLB scenes, modular `.tscn` prefabs, and handmade meshes inside
one level, or use entirely different techniques for separate locations.
The level's physical world is always 3D in every camera mode.

## Author a level

1. Create a scene rooted at `Node3D` and place static geometry using any
   supported Godot 3D authoring tool. Import Blender assets as GLB and wrap
   the imported scene rather than modifying the generated import data.
2. Add physical collision to walkable/solid geometry. A GridMap uses a
   `MeshLibrary` with collision shapes; imported models require explicitly
   configured collision. Visibility never generates or changes collision.
3. Add a `NavigationRegion3D` and bake navigation in the Godot editor for
   the **actual** walkable geometry. Connect regions with `NavigationLink3D`
   for doors as appropriate; navigation is not a camera rendering policy.
4. Place reusable enemy, weapon, door, portal and spawn-point scenes.
   Existing `WorldDoor` and `LocationPortal` handle physical vs detached
   travel independently of the authored geometry.
5. Instance the environment as a sector inside a shared game world (or
   load it through the existing `LocationManager`). Do not duplicate
   Player, CameraRig, Equipment, Combat or input controllers in levels.

A representative scene:

```text
Village (Node3D)
├── ImportedEnvironment (GLB instance)
├── TileFloors (GridMap)
├── Houses (PackedScene instances)
├── DynamicProps (interactable scenes)
├── NavigationRegion3D
├── Arrival (Marker3D)
└── VisibilityTargets (optional; generally parent within each visual)
```

The reference arena is independently editable at `demo/world/arena.tscn`, alongside `demo/world/encounter_sector.tscn`. Both are instanced under `demo/main.tscn`, which owns the single player, camera, shared physical gate, passage slab, remote portal and world services. Arena-local pickup reset configuration and spawn markers remain inside the arena. The arena retains its original demonstration navigation quad; bake detailed navigation when authoring new maps. The current demo uses two connected areas plus cached detached locations.
## Connect levels in the editor

The demo WorldSession composes region and connection nodes; it does not require a custom level root or a geometry format.

1. Instance the level under the shared world. Keep its root at unit scale; yaw rotation and translation are supported.
2. Add a plain Node under WorldSession with `demo/world/sector_region.gd`. Set a unique `sector_id`, `root_path`, local X/Z `bounds_min` and `bounds_max`, and optional `spawn_path` for scripted travel. The oriented footprint is independent of colliders. The resolver selects the deepest containing footprint, or the nearest if outside all footprints; ties use author order. The current region is retained within the configured hysteresis margin. A region is preloaded within the configured distance, or while its live pursuing enemies need it.
3. Group the level's top-level static visual wrappers as `action5_sector_visual` (e.g. floor, wall StaticBody3D, imported Node3D wrapper, light or prop). Keep mobile enemy and weapon roots outside these wrappers; their visibility follows their current spatial region. Use `extra_visual_paths` only for shared scene-composition props, not per-mesh lists. Wrap a MeshInstance3D or GridMap targeted by camera visibility in a parent Node3D so the two policies affect different nodes.
4. Add a Node under WorldSession with `demo/world/sector_connection.gd`; set `first` and `second` to sector IDs, and `door_path` to the shared physical WorldDoor (empty for an ungated opening). A door is responsible for its collider and NavigationLink3D. Invalid endpoints and missing or incompatible doors are reported and excluded; a door may belong to only one connection. Region validation reports invalid bounds, missing markers and direct camera/sector visibility ownership overlap. Open connections permit reachability/discovery; a closed connection cuts the graph unless another open route exists. This is room-level occlusion, not optical portal ray tracing. Use actual wall geometry for physical obstruction.
5. Choose each region's Entry Policy. Restore Previous keeps the scene instance. Start Fresh either restores scene-owned state participants or replaces the region with its optional `reset_scene`. Inventory stays on the shared player. Loose drops are cleared according to their current spatial region, not where they were originally dropped; cached detached locations manage their own items. Use scene-local spawn markers for replacement scenes.
6. Bake navigation and create the required physical doorway/opening; add a NavigationLink3D when needed. Camera bounds are unioned from the same configured region roots. Connected walking never calls scripted travel.

The reference third rotated footprint is exercised in `tests/level02_sector_suite.gd`. More elaborate shapes can be composed as smaller oriented sectors; this adapter is horizontal, not a stacked-floor or arbitrary polygon resolver. Side-scroller lane remains a game-specific world-X/Z policy; author a straight reachable lane if the same map must be playable in that mode.

## Visibility policies

Attach `Action5VisibilityTarget` as a child of an authored **visual**
root (StaticBody3D, Node3D wrapper, MeshInstance3D or GridMap), assign
an `Action5VisibilityPolicy` Resource, and add one
`Action5VisibilityController` to the shared world. Set its actor and
view-manager NodePaths. The target is discovered when the level is inserted,
including cached detached `PackedScene` locations.

- `visual_root_path`: sibling/parent path to the geometry whose visual
  descendants should be controlled. Imported GLB hierarchy is supported.
- `proximity_shape_path`: optional `CollisionShape3D` with `BoxShape3D`
  for precise long-wall horizontal footprint distance. If missing, bounds
  of contained `MeshInstance3D` nodes determine proximity.
- `hidden_modes`: hide visuals in selected camera modes, immediately.
- `fade_modes`: apply proximity opacity to eligible mesh surfaces in
  selected views. The same mode may have hide and fade enabled; hide wins.
- `fade_start_distance`, `fully_faded_distance`,
  `closest_opacity`, `fade_speed`: configurable visual transition.

The demo uses `demo/world/visibility/outer_wall.tres` for ordinary
exterior walls and `foreground_wall.tres` for the additional side-view
hide. They intentionally preserve opaque FPS and top-down exteriors.
To make a roof hide in top-down only, set `hidden_modes` to Top Down,
leaving fading disabled. To make a tree fade in isometric, select
Isometric under `fade_modes`; the tree's collision stays unchanged.

Only `StandardMaterial3D` can alpha-fade, including either a mesh-wide
`material_override` or compatible mesh surfaces. The renderer creates
cached private material duplicates for Godot's Compatibility/WebGL2
renderer; it restores the exact original overrides, authored visibility
and shadow flags when opacity returns to normal, when a target is
removed (even if its mesh survives), or when the controller exits.
Hide-only targets do not allocate translucent material duplicates.
Other material types and `GridMap` support hide/show only. A GridMap's
cells are not separately addressable `MeshInstance3D` objects; for
individual fades, isolate visual chunks in separate GridMaps or prefab
meshes instead of generating one Node3D per tile.

Do **not** overlap multiple VisibilityTargets on the same mesh; each
visual must have one presenter owner. `RoomVisibility` operates at the
parent scene level; this view policy does not override a hidden room or
change enemy discovery, physical doors, collision, navigation or raycasts.
For room occlusion, the game-level adapter uses authored sector visual wrappers and door connectivity separately from camera fading.

## Runtime and performance

The controller registers target nodes on scene insertion rather than
scanning all geometry each frame. It processes only opted-in targets,
prunes unloaded/reparented instances, and reuses any transparent material
copies. The present update loop also visits hide-only targets each frame;
those targets do not allocate fade materials. Avoid attaching targets
to unrelated level geometry that never requires a visibility policy.
For huge environments, split authored geometry into independently
controllable chunks and profile native and WebGL2 builds before adding
automatic occlusion raycasts or per-cell material changes.

## Acceptance

`tests/world_visibility_suite.gd` checks a nested imported-style geometry
wrapper, independent view masks, material surfaces and mesh-wide overrides,
authored-state restoration on target removal, physical collision,
dynamic unloading and GridMap group visibility.
The existing D08 suites cover arena/dungeon/remote visibility, view
switching and fresh-entry re-instancing.

## GridMap dungeon reference

Open `demo/world/encounter_sector.tscn` independently in the editor. Its Floor/Tiles, EastWall/Tiles and RoofVisuals/Tiles use `dungeon_tiles.tres`. The palette uses two-metre X/Z cells, Center Y disabled, primitive meshes and matching BoxShape3D transforms. Floor and corridor tiles meet at Y=0; wall, corner, roof, low step, platform and doorway lintel are reusable palette entries. The physical shared gate and navigation link remain in main.tscn; the lintel tile is not a replacement for the gate. North and south retain individually fadeable meshes. East wall hides as one group in beat-em-up and isometric. Roof visuals are FPS-only, with the original separate authoritative ceiling collider and exterior tint preserved. Neither policy removes collision.

For a new palette tile, duplicate an existing item in the MeshLibrary inspector (or export a MeshLibrary from a plain scene of MeshInstance3D/StaticBody3D children); match mesh and shape transforms, preserve existing item IDs, and paint or rotate in the GridMap editor. Use a separate GridMap for visual groups. Do not generate a gameplay node per cell. All fixed geometry, including the traversal fixture, is authored in scenes rather than built at runtime.

To rebake, open the dungeon scene alone (not main), select NavigationRegion3D and choose Bake NavigationMesh. The resource uses the dungeon_navigation_source group and layer-1 static colliders; new solid geometry must join that group, directly or under an existing group member. The original physical ceiling is above the bake bounds; the roof visuals and NPCs are excluded. Save dungeon_navigation.tres with the scene. The shared NavigationLink3D remains owned by the existing physical door. Check navigation debug overlay and enemy pursuit after each bake. No runtime bake or hand-authored navigation ring is required.

Manual verification: start with `make run`, acquire Gun or Sword, open the east gate and walk into the tiled dungeon. Verify the closed gate hides the opposite room and blocks shots, opening permits pursuit, all five views use the same player and equipment, mode 4 can jump the center obstacle and reach EXIT, mode 2/3 maintain visibility, mode 5 has no roof obstruction, and mode 1 shows solid geometry. Revisit normally and with Start Fresh, verifying inventory remains carried. Repeat on the native and Web builds. Use F8 to inspect geometry and navigation. Run `make check` and the existing Full E2E workflow; record latest-head results separately from visual acceptance.
