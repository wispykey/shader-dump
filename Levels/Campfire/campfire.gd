extends Node3D

func _ready() -> void:
	FmodServer.set_global_parameter_by_name_with_label("Surface", "Grass")
