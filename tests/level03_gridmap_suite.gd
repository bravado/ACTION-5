extends RefCounted
## Regression on the actual connected dungeon, not a second gameplay world.

func run_tests(tree: SceneTree, verify: Callable) -> void:
    var world := preload("res://demo/main.tscn").instantiate() as Node3D
    world.position = Vector3(240, 0, 0)
    tree.root.add_child(world)
    await tree.process_frame
    var room := world.get_node("EncounterSector") as Node3D
    var floor := room.get_node("Floor/Tiles") as GridMap
    var wall := room.get_node("EastWall/Tiles") as GridMap
    var roof := room.get_node("RoofVisuals/Tiles") as GridMap
    var nav := room.get_node("NavigationRegion3D") as NavigationRegion3D
    var player := world.get_node("Player") as CharacterBody3D
    var session = world.get_node("WorldSession")
    var views = world.get_node("ViewManager")
    verify.call(room.get_script() == null and floor.mesh_library.get_item_list().size() == 8,
        "LEVEL-03 plain dungeon scene owns a reusable eight-piece MeshLibrary")
    verify.call(floor.get_used_cells().size() == 96 and wall.get_used_cells().size() == 8
        and roof.get_used_cells().size() == 96 and floor.get_cell_item(Vector3i(0, 0, 3)) == 1,
        "LEVEL-03 real painted floor, corridor, wall and roof groups are saved")
    verify.call(nav.navigation_mesh != null and nav.navigation_mesh.get_polygon_count() > 0
        and nav.navigation_mesh.resource_path == "res://demo/world/dungeon_navigation.tres",
        "LEVEL-03 navigation is loaded from the saved native NavigationMesh")
    verify.call(session.travel_to(player, &"encounter"),
        "LEVEL-03 original player can enter the connected tiled dungeon")
    for i in range(4):
        await tree.physics_frame
    var space := player.get_world_3d().direct_space_state
    var query := PhysicsRayQueryParameters3D.create(room.to_global(Vector3(-8, 2, -4)),
        room.to_global(Vector3(-8, -1, -4)), 1)
    var hit := space.intersect_ray(query)
    verify.call(not hit.is_empty() and absf((hit.get("position", Vector3.INF) as Vector3).y) < 0.05,
        "LEVEL-03 floor tile is an authoritative physical surface")
    var actor_id := player.get_instance_id()
    var equipment_id := player.get_node("Equipment").get_instance_id()
    for index in range(5):
        views.switch_view(index)
        await tree.process_frame
        verify.call(roof.visible == (index == 0)
            and player.get_instance_id() == actor_id
            and player.get_node("Equipment").get_instance_id() == equipment_id,
            "LEVEL-03 view %d preserves actor/equipment and applies roof policy" % (index + 1))
        var ray := PhysicsRayQueryParameters3D.create(room.to_global(Vector3(10, 1, -4)),
            room.to_global(Vector3(13, 1, -4)), 1)
        verify.call(not space.intersect_ray(ray).is_empty(),
            "LEVEL-03 tiled wall remains physically opaque in view %d" % (index + 1))
    world.queue_free()
    await tree.process_frame
