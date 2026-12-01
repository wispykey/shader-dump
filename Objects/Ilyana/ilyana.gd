extends CharacterBody3D
@export var acceleration: float = 100.
@export var max_speed: float = 10.
@export var camera: Node3D
@export var extra_rotation: float = 45.

@onready var anim_tree := $AnimationTree
@onready var anim_player := $AnimationPlayer
@onready var magic_circle: MagicCircle = $MagicCircle

@export var base_cast_distance: float = 8.
@export var skill_loadout: Array[PackedScene] = []

@export var min_skill_distance_from_wall = 2.0

@onready var raycast := %RayCast

@onready var model = $GeneralSkeleton/Model

enum AnimationNames {
	IDLE = 0,
	RUN_FORWARDS = 1,
	RUN_FORWARDS_CASTING = 2,
}

var anim_vals: Dictionary = {
	AnimationNames.IDLE: 1.,
	AnimationNames.RUN_FORWARDS: 0.,
	AnimationNames.RUN_FORWARDS_CASTING: 0.,
}

var blend_speed: float = 10.
var curr_anim_enum = AnimationNames.IDLE


func handle_animations(delta: float):
	for anim in anim_vals.keys():
		if anim == curr_anim_enum:
			anim_vals[anim] = lerpf(anim_vals[anim], 1., blend_speed * delta)
		else:
			anim_vals[anim] = lerpf(anim_vals[anim], 0., blend_speed * delta)

	update_animation_tree()
	
	
func update_animation_tree():
	# This is annoying, relies on coupled animation name strings :(
	anim_tree["parameters/RunForwards/blend_amount"] = anim_vals[AnimationNames.RUN_FORWARDS]
	anim_tree["parameters/RunForwardsCasting/blend_amount"] = anim_vals[AnimationNames.RUN_FORWARDS_CASTING]
	#anim_tree["parameters/Idle/blend_amount"] = anim_vals[AnimationNames.IDLE]

func _ready() -> void:
	$HackyAnimTimer.timeout.connect(set_next_anim_enum.bind(AnimationNames.RUN_FORWARDS))
	
	raycast.target_position.z = base_cast_distance * 2.0
	
	play_load_in_animation()
	GameEvents.portal_interacted.connect(_on_portal_interacted)

func _process(delta: float) -> void:
	
	if GameEvents.in_transition:
		return
		
	if Input.is_action_just_pressed("hotbar_1_skill_1"):
		use_skill(0)
	elif Input.is_action_just_pressed("hotbar_1_skill_2"):
		use_skill(1)
	elif Input.is_action_just_pressed("hotbar_1_skill_3"):
		use_skill(2)
	elif Input.is_action_just_pressed("hotbar_1_skill_4"):
		use_skill(3)
	elif Input.is_action_just_pressed("hotbar_1_skill_5"):
		use_skill(4)
	
	if Input.is_action_just_pressed("interact"):
		GameEvents.interact.emit()
	


func _physics_process(delta: float) -> void:
	
	var input_dir := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_backward")
	var direction := Vector3(input_dir.x, 0, input_dir.y).normalized()
	
	direction = direction.rotated(Vector3.UP, camera.global_rotation.y)
	
	if direction: 
		direction *= max_speed
		velocity.x = move_toward(velocity.x, direction.x, delta * acceleration)
		velocity.z = move_toward(velocity.z, direction.z, delta * acceleration)
		if curr_anim_enum != AnimationNames.RUN_FORWARDS_CASTING:
			curr_anim_enum = AnimationNames.RUN_FORWARDS
		
	else:
		velocity.x = move_toward(velocity.x, 0, delta * acceleration)
		velocity.z = move_toward(velocity.z, 0, delta * acceleration)
		if curr_anim_enum != AnimationNames.RUN_FORWARDS_CASTING:
			curr_anim_enum = AnimationNames.IDLE
		velocity = Vector3.ZERO
	
	move_and_slide()
	handle_animations(delta)
	
	$GeneralSkeleton.rotation.y = $SpringArmPivot.rotation.y + PI

	
func set_next_anim_enum(anim_enum: AnimationNames):
	curr_anim_enum = anim_enum

func handle_footsteps():
	# Blending causes 'running' to be active even during 'idle'
	# So we need to manually mute footsteps, currently
	if anim_vals[AnimationNames.IDLE] > 0.5:
		return
	$Footsteps.play()

	
func use_skill(skill_index: int):
	if not $SkillTimer.is_stopped():
		return

	$SkillTimer.start()
	
	if skill_index >= len(skill_loadout):
		print("Skill index out of range")
		return
	
	# Quick solution to have lightning at a different distance
	var base_cast_distance_of_skill = base_cast_distance
	
	# Eventually make this a lookup with other per-skill info
	match skill_index:
		0:
			magic_circle.play_cast_finish(Color(1.0, 0.884, 0.42, 1.0))
			base_cast_distance_of_skill *= 2.0
		1:
			magic_circle.play_cast_finish(Color.POWDER_BLUE)
		2: 
			magic_circle.play_cast_finish(Color.PALE_GREEN)		
			# Should rotation be random?
		3:
			magic_circle.play_cast_finish(Color.BURLYWOOD)
		4:
			magic_circle.play_cast_finish(Color.SKY_BLUE)
		_:
			magic_circle.play_cast_finish()
	
	var skill_inst = skill_loadout[skill_index].instantiate()
	var spring_rotation = $SpringArmPivot.rotation.y + PI/2
	var cast_distance = Vector3(cos(spring_rotation), 0, -sin(spring_rotation)) * base_cast_distance_of_skill
	owner.add_child(skill_inst) if owner else add_child(skill_inst)


	if raycast.is_colliding():
		var other = raycast.get_collision_point()
		var distance_to_other = global_position.distance_to(other)
		
		if distance_to_other < base_cast_distance_of_skill:		
			var direction_to_other = global_position.direction_to(other)
			cast_distance = Vector3(cos(spring_rotation), 0, -sin(spring_rotation)) * distance_to_other
			cast_distance -= direction_to_other * min_skill_distance_from_wall
		
	skill_inst.global_position = global_position + cast_distance
	
	# Prevent lightning from teleporting player below a fixed y=0 ground level
	# when used close to a wall
	skill_inst.global_position.y = max(0., skill_inst.global_position.y)
	
	# Always faces player at spawn time
	skill_inst.rotation.y = $SpringArmPivot.rotation.y
	
	if skill_index == 1 or skill_index == 2:
		skill_inst.rotation.y += randf_range(-PI/2, PI/2)

	curr_anim_enum = AnimationNames.RUN_FORWARDS_CASTING
	$HackyAnimTimer.start()
	
	# Lightning teleport
	if skill_index == 0:
		global_position = skill_inst.global_position
		skill_inst.scale *= 0.6


func play_load_in_animation():
	
	var tween = create_tween()
	
	model.material_override = preload("res://Objects/Ilyana/hologram_shader_material.tres")
	model.material_override.set_shader_parameter("y_cutoff_threshold", 3.0)
	
	tween.tween_property(model.material_override, 'shader_parameter/y_cutoff_threshold', 0.0, 2.0)

	tween.tween_callback(_complete_load_in_animation)
	$HologramIn.play()

	
	
func _complete_load_in_animation():
	model.material_override = null
	GameEvents.in_transition = false


func _on_portal_interacted(destination: PackedScene):
	play_load_out_animation(destination)

func play_load_out_animation(destination: PackedScene):
	
	var tween = create_tween()
	
	model.material_override = preload("res://Objects/Ilyana/hologram_shader_material.tres")
	model.material_override.set_shader_parameter("y_cutoff_threshold", 0.0)
	
	tween.tween_property(model.material_override, 'shader_parameter/y_cutoff_threshold', 3.0, 2.0)

	tween.tween_callback(get_tree().change_scene_to_packed.bind(destination))
	
	$HologramOut.play()
