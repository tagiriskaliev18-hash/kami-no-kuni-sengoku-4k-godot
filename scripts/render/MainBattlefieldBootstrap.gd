extends Node3D

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — Main Battlefield Scene Orchestrator
# Wires WorldController (4K renderer + C# SimBridge) -> RtsCameraInput -> RtsHud
# =============================================================================

var world: WorldController
var cam_input: RtsCameraInput
var hud: RtsHud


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
