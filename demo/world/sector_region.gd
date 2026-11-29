extends Node
## A scene-composed oriented horizontal footprint and lifecycle configuration.
## The footprint is in the level root's local X/Z coordinates. No collision
## or camera policy is inferred from the geometry or changed by membership.
@export var sector_id: StringName
@export var root_path: NodePath
@export var spawn_path: NodePath
@export var bounds_min: Vector2 = Vector2(-10, -10)
@export var bounds_max: Vector2 = Vector2(10, 10)
@export var always_active: bool = false
@export_enum("Restore previous", "Start fresh") var entry_policy: int = 0
## Optional replacement prefab; without one, use registered state participants.
@export var reset_scene: PackedScene
## Shared composition props outside the level (e.g. a portal or passage slab).
@export var extra_visual_paths: Array[NodePath] = []

var active: bool = true
var initial_state: Dictionary = {}
var actors: Dictionary = {}
var _navigation: Array[Dictionary] = []


func level_root() -> Node3D:
    return get_node_or_null(root_path) as Node3D


func spawn() -> Node3D:
    return get_node_or_null(spawn_path) as Node3D if not spawn_path.is_empty() else null


## Inspect scene-owned configuration without mutating it.
func configuration_errors() -> Array[String]:
    var errors: Array[String] = []
    if sector_id == &"" or sector_id == &"remote":
        errors.append("sector_id must be nonempty and cannot be remote")
    var root := level_root()
    if root == null:
        errors.append("root_path must resolve to a level Node3D")
    if not bounds_min.is_finite() or not bounds_max.is_finite() \
            or bounds_min.x >= bounds_max.x or bounds_min.y >= bounds_max.y:
        errors.append("bounds_min must be finite and smaller than bounds_max")
    if not spawn_path.is_empty() and not spawn() is Marker3D:
        errors.append("spawn_path must resolve to a Marker3D")
    for path in extra_visual_paths:
        if not get_node_or_null(path) is Node3D:
            errors.append("extra visual path does not resolve: " + str(path))
    if root == null:
        return errors
    var wrappers := visual_roots()
    for target in root.find_children("*", "", true, false):
        if target is Action5VisibilityTarget:
            for visual in target.visuals():
                if wrappers.has(visual):
                    errors.append("wrap camera-controlled visual in a separate sector Node3D: " + str(visual.name))
    return errors


## Signed distance: negative inside; Euclidean distance outside. Root scale
## should be one (use authored geometry dimensions instead of root scaling).
func distance_to(point: Vector3) -> float:
    var root := level_root()
    if root == null:
        return INF
    var local := root.to_local(point)
    var p := Vector2(local.x, local.z)
    var center := (bounds_min + bounds_max) * 0.5
    var half := (bounds_max - bounds_min) * 0.5
    var q := (p - center).abs() - half
    return Vector2(maxf(q.x, 0), maxf(q.y, 0)).length() + minf(maxf(q.x, q.y), 0)


func visual_roots() -> Array[Node3D]:
    var result: Array[Node3D] = []
    var root := level_root()
    if root != null:
        for child in root.get_children():
            if child is Node3D and child.is_in_group(&"action5_sector_visual"):
                result.append(child)
    for path in extra_visual_paths:
        var visual := get_node_or_null(path) as Node3D
        if visual != null:
            result.append(visual)
    return result


func set_active(value: bool) -> void:
    var root := level_root()
    if root == null or value == active:
        return
    active = value
    if value:
        root.process_mode = Node.PROCESS_MODE_INHERIT
        for entry in _navigation:
            var node: Node = entry["node"].get_ref()
            if is_instance_valid(node):
                node.set("enabled", entry["enabled"])
        _navigation.clear()
    else:
        for node in root.find_children("*", "", true, false):
            if node is CollisionObject3D:
                (node as CollisionObject3D).disable_mode = CollisionObject3D.DISABLE_MODE_REMOVE
            elif node is NavigationRegion3D or node is NavigationLink3D:
                _navigation.append({"node": weakref(node), "enabled": node.enabled})
                node.enabled = false
        root.process_mode = Node.PROCESS_MODE_DISABLED


func capture_initial(group: StringName) -> void:
    var root := level_root()
    if root == null:
        return
    for participant in root.find_children("*", "", true, false):
        if participant.is_in_group(group) and participant.has_method("capture_state"):
            initial_state[str(root.get_path_to(participant))] = participant.call("capture_state")


func reset() -> bool:
    var root := level_root()
    if root == null:
        return false
    if reset_scene != null:
        var replacement := reset_scene.instantiate() as Node3D
        if replacement == null:
            return false
        var parent := root.get_parent()
        var index := root.get_index()
        replacement.name = root.name
        replacement.transform = root.transform
        root.free()
        actors.clear()
        _navigation.clear()
        parent.add_child(replacement)
        parent.move_child(replacement, index)
        active = true
        return true
    for path in initial_state:
        var participant := root.get_node_or_null(NodePath(path))
        if participant == null:
            continue
        if participant.has_method("reset_to_initial"):
            participant.call("reset_to_initial")
        elif participant.has_method("restore_state"):
            participant.call("restore_state", (initial_state[path] as Dictionary).duplicate(true))
    return true
