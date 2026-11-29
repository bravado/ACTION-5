extends Node
## An authored edge in the connected-world graph. The physical door owns
## collision, interaction and navigation; this adapter only reads its state.
@export var first: StringName
@export var second: StringName
@export var door_path: NodePath


func door() -> Node3D:
    return get_node_or_null(door_path) as Node3D


func other(id: StringName) -> StringName:
    if id == first:
        return second
    if id == second:
        return first
    return &""


func configuration_errors(regions: Dictionary) -> Array[String]:
    var errors: Array[String] = []
    if first == second or not regions.has(first) or not regions.has(second):
        errors.append("connection requires two distinct registered sector IDs")
    if not door_path.is_empty():
        var gate := door()
        if gate == null or not gate.has_signal(&"state_changed") or not ("open" in gate):
            errors.append("door_path must resolve to a WorldDoor-compatible node")
    return errors


func is_open() -> bool:
    var gate := door()
    return door_path.is_empty() or (gate != null and bool(gate.get("open")))
