extends SceneTree

func _initialize() -> void:
    call_deferred("_bake")


func _bake() -> void:
    var arena := (load("res://demo/world/arena.tscn") as PackedScene).instantiate()
    root.add_child(arena)
    var mesh := NavigationMesh.new()
    mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
    mesh.geometry_collision_mask = 1
    mesh.cell_size = 0.25
    mesh.cell_height = 0.25
    mesh.agent_height = 1.8
    mesh.agent_radius = 0.5
    mesh.agent_max_climb = 0.3
    mesh.filter_baking_aabb = AABB(Vector3(-14, -0.5, -9), Vector3(28, 4, 18))
    var source := NavigationMeshSourceGeometryData3D.new()
    NavigationServer3D.parse_source_geometry_data(mesh, source, arena)
    NavigationServer3D.bake_from_source_geometry_data(mesh, source)
    var path := "res://demo/world/arena_navigation.tres"
    if mesh.get_polygon_count() == 0 or ResourceSaver.save(mesh, path) != OK:
        push_error("Arena bake failed")
        quit(1)
        return
    print("ACTION5_ARENA_NAV_BEGIN")
    print(FileAccess.get_file_as_string(path))
    print("ACTION5_ARENA_NAV_END")
    arena.free()
    quit()
