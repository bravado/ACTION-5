extends SceneTree
## Temporary development-only native bake; never invoked by the game.
func _initialize() -> void:
    call_deferred("_bake")


func _bake() -> void:
    var stage := preload("res://demo/world/encounter_sector.tscn").instantiate()
    stage.process_mode = Node.PROCESS_MODE_DISABLED
    root.add_child(stage)
    var region := stage.get_node("NavigationRegion3D") as NavigationRegion3D
    var mesh := region.navigation_mesh
    var source := NavigationMeshSourceGeometryData3D.new()
    NavigationServer3D.parse_source_geometry_data(mesh, source, region)
    NavigationServer3D.bake_from_source_geometry_data(mesh, source)
    if mesh.get_polygon_count() == 0:
        push_error("Dungeon native bake returned no navigation polygons")
        quit(1)
        return
    var path := "res://demo/world/dungeon_navigation.tres"
    if ResourceSaver.save(mesh, path) != OK:
        push_error("Cannot save dungeon navigation resource")
        quit(1)
        return
    print("ACTION5_DUNGEON_NAV_BEGIN")
    print(FileAccess.get_file_as_string(path))
    print("ACTION5_DUNGEON_NAV_END")
    stage.free()
    quit()
