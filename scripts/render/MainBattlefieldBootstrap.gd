extends Node3D

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — Main Battlefield Scene Orchestrator
# Wires WorldController (4K renderer + C# SimBridge) -> RtsCameraInput -> RtsHud
# =============================================================================

var world: WorldController
var cam_input: RtsCameraInput
var hud: RtsHud
var tutorial_director: TutorialDirector


func _ready() -> void:
	world = WorldController.new()
	world.name = "WorldController"
	add_child(world)

	cam_input = RtsCameraInput.new()
	cam_input.name = "RtsCameraInput"
	add_child(cam_input)
	cam_input.setup(world)

	hud = RtsHud.new()
	hud.name = "RtsHud"
	add_child(hud)
	hud.setup(world, cam_input)

	var gs := get_node_or_null("/root/GameSettings")
	var is_tut: bool = (world.sim_bridge != null and world.sim_bridge.has_method("IsTutorialMode") and bool(world.sim_bridge.IsTutorialMode())) \
		or (gs != null and str(gs.mode).to_lower() == "tutorial")
	if is_tut:
		tutorial_director = TutorialDirector.new()
		tutorial_director.name = "TutorialDirector"
		add_child(tutorial_director)
		tutorial_director.setup(world, cam_input, hud)
