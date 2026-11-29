extends RefCounted
## Add an independently authored third level before startup; no changes to
## the player, camera, AI, equipment, or the demo's runtime controllers.
const Region = preload("res://demo/world/sector_region.gd")
const Connection = preload("res://demo/world/sector_connection.gd")


func _ticks(tree: SceneTree, count: int) -> void:
    for i in range(count):
        await tree.physics_frame


func run_tests(tree: SceneTree, verify: Callable) -> void:
    var stage := (load("res://demo/main.tscn") as PackedScene).instantiate() as Node3D
    stage.position = Vector3(4600, 0, 4600)
    var third := (load("res://tests/fixtures/rotated_sector.tscn") as PackedScene).instantiate() as Node3D
    third.position = Vector3(26, 0, -15.5)
    third.rotation.y = PI * 0.25
    # The sector owns a parent wrapper; camera policy owns only its mesh.
    var floor_wrapper := third.get_node("Floor") as Node3D
    var floor_mesh := floor_wrapper.get_node("Mesh") as MeshInstance3D
    var view_policy := Action5VisibilityPolicy.new()
    # First-person hide isolates visual composition from the optional side lane.
    view_policy.hidden_modes = 1 << Action5ViewProfile.Mode.FIRST_PERSON
    view_policy.fade_modes = 6
    var view_target := Action5VisibilityTarget.new()
    view_target.policy = view_policy
    view_target.visual_root_path = ^".."
    floor_mesh.add_child(view_target)
    stage.add_child(third)
    var dungeon := stage.get_node("EncounterSector") as Node3D
    # Author a real opening at the north side for this fixture.
    dungeon.get_node("NorthWall").free()
    var second_gate := stage.get_node("EncounterDoor").duplicate() as Node3D
    second_gate.name = "ThirdGate"
    second_gate.position = Vector3(26, 0, -8)
    second_gate.rotation.y = PI * 0.5
    stage.add_child(second_gate)
    var session: Node = stage.get_node("WorldSession")
    var region := Region.new()
    region.sector_id = &"rotated"
    region.root_path = ^"../../RotatedSector"
    region.spawn_path = ^"../../RotatedSector/Arrival"
    region.bounds_min = Vector2(-6, -6)
    region.bounds_max = Vector2(6, 6)
    session.add_child(region)
    var edge := Connection.new()
    edge.first = &"encounter"
    edge.second = &"rotated"
    edge.door_path = ^"../../ThirdGate"
    session.add_child(edge)
    tree.root.add_child(stage)
    for i in range(5):
        await tree.process_frame
    var actor := stage.get_node("Player") as CharacterBody3D
    var views: Node = stage.get_node("ViewManager")
    var original_camera: Camera3D = views.get_active_camera()
    var actor_id := actor.get_instance_id()
    stage.get_node("ActorInput").call("set_enabled", false)
    var hp: Node = actor.get_node("Health")
    hp.set("max_health", 10000.0)
    hp.set("current_health", 10000.0)
    verify.call(region.configuration_errors().is_empty() and edge.configuration_errors({
        &"arena": true, &"encounter": true, &"rotated": true}).is_empty(),
        "LEVEL-02 correctly authored region and edge pass configuration checks")
    var invalid := Connection.new()
    invalid.first = &"rotated"
    invalid.second = &"rotated"
    invalid.door_path = ^"MissingDoor"
    session.add_child(invalid)
    verify.call(invalid.configuration_errors({&"rotated": true}).size() == 2,
        "LEVEL-02 malformed edge diagnoses same endpoint and missing door")
    invalid.free()
    var original_extra_paths := region.extra_visual_paths.duplicate()
    region.extra_visual_paths.append(^"../../RotatedSector/Floor/Mesh")
    verify.call(not region.configuration_errors().is_empty(),
        "LEVEL-02 direct camera/sector visibility ownership conflict is rejected")
    region.extra_visual_paths.assign(original_extra_paths)
    verify.call(session.reachable_from(&"arena").is_read_only(),
        "LEVEL-02 callers cannot mutate cached graph reachability")
    verify.call(session.regions().size() == 3 and session.sector_at(third.global_position) == &"rotated",
        "LEVEL-02 third rotated PackedScene uses the same region resolver")
    verify.call(session.sector_at(stage.to_global(Vector3(14.1, 0, 0)), &"arena") == &"arena"
        and session.sector_at(stage.to_global(Vector3(13.9, 0, 0)), &"encounter") == &"encounter"
        and session.sector_at(stage.to_global(Vector3(16, 0, 0)), &"arena") == &"encounter",
        "LEVEL-02 seam overlap is stable and a fast endpoint crossing is resolved")
    verify.call(not session.is_sector_active(&"rotated") and not third.get_node("Navigation").enabled,
        "LEVEL-02 distant third sector starts with inactive navigation")
    verify.call(session.travel_to(actor, &"encounter"), "LEVEL-02 scripted marker uses configured sector ID")
    actor.global_position = stage.to_global(Vector3(26, 0.15, -6.0))
    actor.velocity = Vector3.ZERO
    await _ticks(tree, 8)
    var floor_node := third.get_node("Floor") as Node3D
    var first_gate: Node = stage.get_node("EncounterDoor")
    verify.call(session.is_sector_active(&"rotated") and not floor_node.visible
        and third.get_node("Navigation").enabled
        and not second_gate.get_node("NavigationLink3D").enabled,
        "LEVEL-02 preload enables physics/navigation but closed gate hides third level")
    for index in range(5):
        views.switch_view(index)
        await tree.process_frame
        verify.call(not floor_node.is_visible_in_tree() and not floor_mesh.is_visible_in_tree(),
            "LEVEL-02 closed third room stays hidden in view %d" % (index + 1))
    views.switch_view(1)
    await _ticks(tree, 3)
    actor.global_position = stage.to_global(Vector3(26, 0.15, -6.0))
    actor.velocity = Vector3.ZERO
    verify.call(not session.allows_acquisition(actor, third.get_node("Arrival")),
        "LEVEL-02 closed edge denies discovery")
    verify.call(second_gate.call("interact", actor), "LEVEL-02 rotated physical gate opens")
    await _ticks(tree, 3)
    verify.call(floor_mesh.is_visible_in_tree(), "LEVEL-02 open room restores camera-controlled mesh")
    views.switch_view(0)
    await tree.process_frame
    verify.call(floor_node.visible and not floor_mesh.is_visible_in_tree(),
        "LEVEL-02 camera hide still applies inside open sector")
    views.switch_view(1)
    await _ticks(tree, 2)
    verify.call(floor_node.visible and session.allows_acquisition(actor, third.get_node("Arrival"))
        and not session.reachable_from(&"rotated").has(&"arena"),
        "LEVEL-02 open edge reveals connected level while another closed edge stays hidden")
    first_gate.call("set_open", true)
    verify.call(session.reachable_from(&"rotated").has(&"arena"),
        "LEVEL-02 reachability follows multiple open connections")
    first_gate.call("set_open", false)
    var before := actor.global_position
    actor.call("set_move_intent", Vector2(0, -1))
    for i in range(100):
        await tree.physics_frame
        if session.current_sector == &"rotated":
            break
    actor.call("clear_motion")
    verify.call(session.current_sector == &"rotated" and actor.get_instance_id() == actor_id
        and actor.global_position.distance_to(before) < 7.0
        and views.get_active_camera() == original_camera,
        "LEVEL-02 physical walking crosses rotated room without replacing or warping actor/camera")
    second_gate.call("set_open", false)
    await _ticks(tree, 4)
    verify.call(not dungeon.get_node("Floor").visible and floor_node.visible,
        "LEVEL-02 closing behind actor hides previous room without hiding current room")
    var original_third_id := third.get_instance_id()
    verify.call(session.travel_to(actor, &"encounter") and session.travel_to(actor, &"rotated")
        and third.get_instance_id() == original_third_id,
        "LEVEL-02 persistent revisit retains third scene and original actor")
    # Drop two real weapons, then move one into another sector. Fresh entry
    # removes loose items by spatial ownership and never carried inventory.
    var equipment := actor.get_node("Equipment")
    var loose := (load("res://demo/equipment/bat.tscn") as PackedScene).instantiate() as Node3D
    stage.add_child(loose)
    loose.global_position = actor.global_position + Vector3(0.4, 0, 0)
    verify.call(equipment.call("pickup", loose) and equipment.call("equip", loose)
        and equipment.call("drop_current"), "LEVEL-02 third room accepts a real dropped weapon")
    var moved := (load("res://demo/equipment/shovel.tscn") as PackedScene).instantiate() as Node3D
    stage.add_child(moved)
    moved.global_position = actor.global_position + Vector3(-0.4, 0, 0)
    verify.call(equipment.call("pickup", moved) and equipment.call("equip", moved)
        and equipment.call("drop_current"), "LEVEL-02 second real drop can move between regions")
    moved.global_position = stage.get_node("Arena/ArenaSpawn").global_position
    var carried := (load("res://demo/equipment/gun.tscn") as PackedScene).instantiate() as Node3D
    stage.add_child(carried)
    carried.global_position = actor.global_position + Vector3(0, 0, 0.4)
    verify.call(equipment.call("pickup", carried), "LEVEL-02 real inventory remains shared")
    region.reset_scene = load("res://tests/fixtures/rotated_sector.tscn")
    session.set_entry_policy(&"rotated", 1)
    verify.call(session.travel_to(actor, &"encounter") and session.travel_to(actor, &"rotated")
        and not is_instance_valid(third) and not is_instance_valid(loose)
        and is_instance_valid(moved) and equipment.inventory.has(carried)
        and actor.get_instance_id() == actor_id,
        "LEVEL-02 fresh rotated room replaces only destination and its spatial drops")
    stage.queue_free()
    await tree.process_frame
