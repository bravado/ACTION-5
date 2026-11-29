extends Node
## Connected level composition. Membership is resolved from authored oriented
## footprints; connections describe visibility/discovery, never teleportation.
const Region = preload("res://demo/world/sector_region.gd")
const Connection = preload("res://demo/world/sector_connection.gd")

signal sector_changed(previous: StringName, current: StringName)
signal sector_activation_changed(id: StringName, active: bool)
signal topology_changed

@export var player_path: NodePath = ^"../Player"
@export var initial_sector: StringName
@export var participant_group: StringName = &"action5_scene_persistable"
@export_range(0.0, 2.0, 0.05) var crossing_hysteresis: float = 0.3
@export_range(1.0, 20.0, 0.5) var preload_distance: float = 6.0
@onready var player: Node3D = get_node_or_null(player_path) as Node3D

var current_sector: StringName
var _regions: Dictionary = {}
var _connections: Array[Connection] = []
var _loose_by_id: Dictionary = {}
var _reachable_cache: Dictionary = {}
var _initial_ready: bool = false


func _ready() -> void:
    current_sector = initial_sector
    var pending_connections: Array[Connection] = []
    for child in get_children():
        if child is Region:
            var errors: Array[String] = child.configuration_errors()
            if _regions.has(child.sector_id):
                errors.append("duplicate sector ID: " + str(child.sector_id))
            for region in _regions.values():
                if region.level_root() == child.level_root():
                    errors.append("level root already belongs to another sector")
            if not errors.is_empty():
                push_error("ACTION5: %s: %s" % [child.name, "; ".join(errors)])
                continue
            _regions[child.sector_id] = child
        elif child is Connection:
            pending_connections.append(child)
    if not _regions.has(current_sector):
        push_error("ACTION5: WorldSession initial_sector must resolve to a configured sector")
        set_physics_process(false)
        return
    for connection in pending_connections:
        var errors: Array[String] = connection.configuration_errors(_regions)
        if not errors.is_empty():
            push_error("ACTION5: %s: %s" % [connection.name, "; ".join(errors)])
            continue
        var gate := connection.door()
        if gate != null and gate.state_changed.is_connected(_on_door_changed):
            push_error("ACTION5: a physical door may belong to only one connection")
            continue
        _connections.append(connection)
        if gate != null:
            gate.state_changed.connect(_on_door_changed)
    if is_instance_valid(player):
        var equipment := player.get_node_or_null("Equipment")
        if equipment != null:
            equipment.weapon_dropped.connect(_on_weapon_dropped)
            equipment.weapon_picked_up.connect(_on_weapon_picked_up)
    get_tree().node_added.connect(_on_node_added)
    for region in _regions.values():
        _register_existing_actors(region)
    call_deferred("_capture_initial")


func regions() -> Array:
    return _regions.values()


func connections() -> Array[Connection]:
    return _connections.duplicate()


func is_sector_active(id: StringName) -> bool:
    return _regions.has(id) and _regions[id].active


func set_entry_policy(id: StringName, policy: int) -> void:
    if _regions.has(id):
        _regions[id].entry_policy = policy


## Stable author order breaks exact ties. Keep the current region until a
## different footprint wins by twice the hysteresis, so a shared seam at
## +/- 0.3 m does not chatter. Endpoint classification also handles fast
## crossings without depending on Area3D enter/exit delivery.
func sector_at(point: Vector3, previous: StringName = &"") -> StringName:
    var best: StringName = &""
    var distance: float = INF
    for id in _regions:
        var score: float = _regions[id].distance_to(point)
        if score < distance:
            distance = score
            best = id
    if _regions.has(previous) and previous != best:
        if _regions[previous].distance_to(point) <= distance + crossing_hysteresis * 2.0:
            return previous
    return best


## Reachability through open edges, independent of physics and camera.
func reachable_from(origin: StringName) -> Dictionary:
    if _reachable_cache.has(origin):
        return _reachable_cache[origin]
    var seen: Dictionary = {}
    if not _regions.has(origin):
        return seen
    var pending: Array[StringName] = [origin]
    seen[origin] = true
    while not pending.is_empty():
        var id: StringName = pending.pop_back()
        for edge in _connections:
            var next := edge.other(id)
            if next != &"" and _regions.has(next) and not seen.has(next) and edge.is_open():
                seen[next] = true
                pending.append(next)
    seen.make_read_only()
    _reachable_cache[origin] = seen
    return seen


## Existing TargetSensor acquisition-only port. Already acquired targets
## retain aggro; physical raycasts/navigation remain owned by gameplay.
func allows_acquisition(observer: Node3D, candidate: Node3D) -> bool:
    if not is_instance_valid(observer) or not is_instance_valid(candidate) \
            or current_sector == &"remote":
        return false
    var world := get_parent()
    if not world.is_ancestor_of(observer) or not world.is_ancestor_of(candidate) \
            or _is_detached(observer) or _is_detached(candidate):
        return false
    return reachable_from(sector_at(observer.global_position)).has(sector_at(candidate.global_position))


func _is_detached(node: Node) -> bool:
    while node != null and node != get_parent():
        if node.is_in_group(&"action5_detached_location"):
            return true
        node = node.get_parent()
    return false


func _register_existing_actors(region: Region) -> void:
    var root := region.level_root()
    if root == null:
        return
    for child in root.find_children("*", "CharacterBody3D", true, false):
        if child.is_in_group(&"action5_enemy"):
            _register_actor(region, child)


func _register_actor(region: Region, actor: Node3D) -> void:
    region.actors[actor.get_instance_id()] = weakref(actor)
    var sensor := actor.get_node_or_null("TargetSensor")
    if sensor != null and sensor.has_method("set_acquisition_gate"):
        sensor.call("set_acquisition_gate", self)


func _on_node_added(node: Node) -> void:
    if node is CharacterBody3D and node.is_in_group(&"action5_enemy"):
        call_deferred("_track_actor", weakref(node))


func _track_actor(reference: WeakRef) -> void:
    if not is_inside_tree():
        return
    var actor := reference.get_ref() as Node3D
    if not is_instance_valid(actor) or not actor.is_inside_tree():
        return
    for region in _regions.values():
        var root: Node3D = region.level_root()
        if is_instance_valid(root) and root.is_ancestor_of(actor):
            _register_actor(region, actor)
            return


func sector_actors(region: Region) -> Array[Node3D]:
    var result: Array[Node3D] = []
    for id in region.actors.keys():
        var actor := region.actors[id].get_ref() as Node3D
        if not is_instance_valid(actor) or not actor.is_inside_tree() or actor.is_queued_for_deletion():
            region.actors.erase(id)
        else:
            result.append(actor)
    return result


func _capture_initial() -> void:
    await get_tree().process_frame
    await get_tree().process_frame
    if not is_inside_tree():
        return
    for region in _regions.values():
        region.capture_initial(participant_group)
    _initial_ready = true
    _update_activation()


func _physics_process(_delta: float) -> void:
    if not _initial_ready or not is_instance_valid(player) or current_sector == &"remote":
        return
    var desired := sector_at(player.global_position, current_sector)
    if desired != current_sector:
        _enter_sector(desired, _regions[desired].entry_policy == 1)
    _update_activation()


func _enter_sector(destination: StringName, start_fresh: bool) -> bool:
    if not _regions.has(destination) or (start_fresh and not reset_sector(destination)):
        return false
    _set_active(destination, true)
    var previous := current_sector
    current_sector = destination
    sector_changed.emit(previous, destination)
    return true


func _update_activation() -> void:
    if not is_instance_valid(player):
        return
    for id in _regions:
        var region: Region = _regions[id]
        var enabled: bool = current_sector != &"remote" and (
            region.always_active or current_sector == id
            or region.distance_to(player.global_position) <= preload_distance
            or _alerted_enemy_needs_processing(region))
        _set_active(id, enabled)


func _alerted_enemy_needs_processing(region: Region) -> bool:
    for npc in sector_actors(region):
        if not bool(npc.get("alive")):
            continue
        if sector_at(npc.global_position) != region.sector_id:
            return true
        var ai := npc.get_node_or_null("AIController")
        if ai != null and ai.get("target") == player:
            return true
    return false


func _set_active(id: StringName, value: bool) -> void:
    var region: Region = _regions[id]
    if region.active != value:
        region.set_active(value)
        sector_activation_changed.emit(id, value)


func _on_door_changed(_open: bool, _locked: bool) -> void:
    _reachable_cache.clear()
    topology_changed.emit()


func enter_detached() -> void:
    if current_sector != &"remote":
        var previous := current_sector
        current_sector = &"remote"
        _update_activation()
        sector_changed.emit(previous, current_sector)


func leave_detached() -> void:
    if current_sector == &"remote":
        var previous := current_sector
        current_sector = sector_at(player.global_position)
        _update_activation()
        sector_changed.emit(previous, current_sector)


func reconcile_actor_sector() -> void:
    if current_sector == &"remote":
        return
    var desired := sector_at(player.global_position)
    if desired != current_sector:
        _enter_sector(desired, false)
    _update_activation()


## Scripted warp is independent from ordinary walking and physical doors.
func travel_to(actor: Node3D, destination: StringName, start_fresh: bool = false) -> bool:
    if not is_inside_tree() or actor != player or not bool(actor.get("alive")) \
            or destination == current_sector or not _regions.has(destination):
        return false
    var region: Region = _regions[destination]
    if not is_instance_valid(region.spawn()):
        return false
    if not _enter_sector(destination, start_fresh or region.entry_policy == 1):
        return false
    var locomotion := actor.get_node_or_null("Locomotion")
    if locomotion != null and locomotion.has_method("stop"):
        locomotion.call("stop")
    actor.global_position = region.spawn().global_position
    if actor is CharacterBody3D:
        actor.velocity = Vector3.ZERO
    _update_activation()
    return true


func reset_sector(id: StringName) -> bool:
    if not _regions.has(id):
        return false
    var region: Region = _regions[id]
    if not region.reset():
        return false
    _clear_loose_in(id)
    _register_existing_actors(region)
    sector_activation_changed.emit(id, region.active)
    topology_changed.emit()
    return true


func _on_weapon_dropped(weapon: Node3D) -> void:
    if is_instance_valid(weapon) and not _is_detached(weapon):
        _loose_by_id[weapon.get_instance_id()] = weakref(weapon)


func _on_weapon_picked_up(weapon: Node3D) -> void:
    if is_instance_valid(weapon):
        _loose_by_id.erase(weapon.get_instance_id())


func _clear_loose_in(id: StringName) -> void:
    for key in _loose_by_id.keys():
        var weapon := (_loose_by_id[key] as WeakRef).get_ref() as Node3D
        if not is_instance_valid(weapon):
            _loose_by_id.erase(key)
        elif not _is_detached(weapon) and sector_at(weapon.global_position) == id:
            _loose_by_id.erase(key)
            if weapon.get("equipment_owner") == null:
                weapon.free()


func _exit_tree() -> void:
    if get_tree().node_added.is_connected(_on_node_added):
        get_tree().node_added.disconnect(_on_node_added)
