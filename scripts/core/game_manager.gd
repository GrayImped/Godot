class_name GameManager
extends Node3D

signal game_initialized
signal mode_changed(new_mode: String)

@export var world_seed: int = 12345
@export var game_mode: String = "standard"  # standard, creative, editor
@export var current_version: String = "1.0.0"

var data_manager: DataManager
var version_control: VersionControl
var save_manager: SaveManager
var simulation_manager: SimulationManager
var world_generator: Node

var player: Node
var factions := {}
var economy_manager: Node

var is_initialized := false
var current_day: int = 1
var current_hour: float = 0.0


func _ready() -> void:
    print("=== The Imped Scy - Game Manager Initializing ===")
    
    # Set up game version
    ProjectSettings.set_setting("application/config/version", current_version)
    
    # Initialize core systems
    initialize_core_systems()
    
    # Wait for systems to be ready
    await get_tree().process_frame
    
    # Load game data
    load_game_data()
    
    # Setup world
    setup_world()
    
    # Find or create player
    find_or_create_player()
    
    # Initialize UI
    setup_ui()
    
    is_initialized = true
    game_initialized.emit()
    
    print("=== Game Manager Initialized ===")


func initialize_core_systems() -> void:
    # Get references to child nodes
    data_manager = $DataManager
    version_control = $VersionControl
    save_manager = $SaveManager
    simulation_manager = $SimulationManager
    world_generator = $WorldGenerator
    
    # Validate systems
    if not data_manager:
        push_error("DataManager not found!")
        return
    
    if not version_control:
        push_error("VersionControl not found!")
        return
    
    # Wait for data to load
    await data_manager.resource_loaded
    
    print("Core systems initialized successfully")


func load_game_data() -> void:
    print("Loading game data definitions...")
    
    # Version validation
    var manifest := version_control.generate_resource_manifest()
    print("Resource manifest generated with " + str(manifest.resources.size()) + " resource types")
    
    # Check compatibility
    var compatibility_result := version_control.check_mod_compatibility({
        "mod_version": "1.0.0",
        "compatible_game_version": current_version,
        "resources": manifest.resources
    })
    
    if compatibility_result.compatible:
        print("All resources compatible with game version " + current_version)
    else:
        push_error("Resource compatibility issues found: " + str(compatibility_result.errors))
    
    print("Game data loaded successfully")


func setup_world() -> void:
    print("Setting up game world...")
    
    # Configure world generator
    if world_generator:
        world_generator.world_seed = world_seed
        print("World seed set to: " + str(world_seed))
    
    # Start world generation
    if world_generator.has_method("generate_world"):
        world_generator.generate_world()
        print("World generation started")
    else:
        push_warning("WorldGenerator does not have generate_world method")


func find_or_create_player() -> void:
    player = get_tree().get_first_node_in_group("player")
    
    if player:
        print("Player found: " + player.name)
    else:
        print("Creating default player...")
        create_default_player()
    
    # Assign player to simulation manager
    if simulation_manager and player:
        simulation_manager.player = player
        print("Player assigned to simulation manager")


func create_default_player() -> void:
    # Create a basic player character
    var player_scene := preload("res://scenes/entities/player.tscn")
    if player_scene:
        player = player_scene.instantiate()
        player.global_position = Vector3(50, 10, 50)  # Starting position
        add_child(player)
        print("Default player created")
    else:
        push_warning("Player scene not found, using basic Node3D")
        player = Node3D.new()
        player.name = "Player"
        player.global_position = Vector3(50, 10, 50)
        add_child(player)
    
    player.add_to_group("player")


func setup_ui() -> void:
    # Create basic UI
    print("Setting up UI...")
    var ui_scene := preload("res://scenes/ui/game_ui.tscn")
    if ui_scene:
        var ui = ui_scene.instantiate()
        add_child(ui)
        print("Game UI created")
    else:
        push_warning("Game UI scene not found")


func _process(delta: float) -> void:
    if not is_initialized:
        return
    
    # Update game time
    update_game_time(delta)
    
    # Update world simulation
    update_world_simulation(delta)


func update_game_time(delta: float) -> void:
    # Game time: 1 real second = 1 game minute
    current_hour += delta * (1.0 / 60.0) * 60.0  # 60x speed (1 hour per minute)
    
    if current_hour >= 24.0:
        current_hour -= 24.0
        current_day += 1
        on_new_day()


func update_world_simulation(delta: float) -> void:
    # Delegate to simulation manager
    if simulation_manager:
        # Simulation manager handles LOD and entity updates
        pass


func on_new_day() -> void:
    print("Day " + str(current_day) + " begins")
    
    # Trigger daily events
    save_manager.auto_save()
    update_faction_relationships()
    process_settlement_economy()


func update_faction_relationships() -> void:
    # Update faction relationships over time
    var faction_manager = get_tree().get_first_node_in_group("faction_manager")
    if faction_manager and faction_manager.has_method("update_daily_relationships"):
        faction_manager.update_daily_relationships()


func process_settlement_economy() -> void:
    # Update all settlements
    var settlements := get_tree().get_nodes_in_group("settlements")
    for settlement in settlements:
        if settlement.has_method("update_market_dynamics"):
            settlement.update_market_dynamics()


func save_game(slot: int) -> void:
    if save_manager:
        save_manager.save_game(slot, SaveManager.SaveType.MANUAL)


func load_game(slot: int) -> void:
    if save_manager:
        save_manager.load_game(slot)


func quick_save() -> void:
    if save_manager:
        save_manager.quick_save()


func quick_load() -> void:
    if save_manager:
        save_manager.quick_load()


func set_game_mode(new_mode: String) -> void:
    game_mode = new_mode
    mode_changed.emit(new_mode)
    
    match new_mode:
        "creative":
            enable_creative_mode()
        "editor":
            enable_editor_mode()
        _:
            enable_standard_mode()


func enable_standard_mode() -> void:
    print("Switched to standard gameplay mode")
    
    if simulation_manager:
        simulation_manager.simulation_enabled = true


func enable_creative_mode() -> void:
    print("Switched to creative mode (god mode)")
    
    if simulation_manager:
        simulation_manager.simulation_enabled = true
    
    # Enable god mode for player
    if player and player.has_method("set_god_mode"):
        player.set_god_mode(true)


func enable_editor_mode() -> void:
    print("Switched to editor mode")
    
    if simulation_manager:
        simulation_manager.simulation_enabled = false
    
    # Open in-game editor
    open_ingame_editor()


func open_ingame_editor() -> void:
    var editor_scene := preload("res://scenes/ui/editor.tscn")
    if editor_scene:
        var editor = editor_scene.instantiate()
        add_child(editor)
        print("In-game editor opened")


func get_world_seed() -> int:
    return world_seed


func get_world_time() -> Dictionary:
    return {
        "day": current_day,
        "hour": int(current_hour),
        "minute": int((current_hour - int(current_hour)) * 60)
    }


func get_game_stats() -> Dictionary:
    var stats := {
        "day": current_day,
        "hour": current_hour,
        "world_seed": world_seed,
        "game_mode": game_mode,
        "version": current_version
    }
    
    # Add entity counts
    var entities := get_tree().get_nodes_in_group("entities")
    stats["total_entities"] = entities.size()
    
    # Add settlement count
    var settlements := get_tree().get_nodes_in_group("settlements")
    stats["total_settlements"] = settlements.size()
    
    # Add chunk info
    var chunks := get_tree().get_nodes_in_group("chunks")
    stats["loaded_chunks"] = chunks.size()
    
    return stats


func _input(event: InputEvent) -> void:
    # Debug controls
    if event is InputEventKey:
        if event.pressed:
            match event.keycode:
                KEY_F5:
                    quick_save()
                KEY_F9:
                    quick_load()
                KEY_F1:
                    set_game_mode("creative")
                KEY_F2:
                    set_game_mode("editor")
                KEY_F3:
                    set_game_mode("standard")
                KEY_F10:
                    print_debug_info()


func print_debug_info() -> void:
    print("=== Debug Information ===")
    print("Game Mode: " + game_mode)
    print("Version: " + current_version)
    print("Day: " + str(current_day))
    print("Time: " + str(int(current_hour)) + ":" + str(int((current_hour - int(current_hour)) * 60)))
    print("World Seed: " + str(world_seed))
    
    if simulation_manager:
        var sim_stats := simulation_manager.get_simulation_stats()
        print("Simulation Stats: " + str(sim_stats))
    
    if data_manager:
        var data_stats := data_manager.get_resource_stats()
        print("Data Stats: " + str(data_stats))
    
    if save_manager:
        var saves := save_manager.list_save_slots()
        print("Saved Games: " + str(saves))
    
    print("=======================")


func _exit_tree() -> void:
    # Cleanup on exit
    if save_manager:
        save_manager.auto_save()


# API functions for mods and external systems

func register_faction(faction_id: String, faction_data: Dictionary) -> void:
    factions[faction_id] = faction_data


func get_faction(faction_id: String) -> Dictionary:
    return factions.get(faction_id, {})


func trigger_world_event(event_type: String, event_data: Dictionary) -> void:
    print("World event triggered: " + event_type)
    
    # Handle different event types
    match event_type:
        "bandit_raid":
            _trigger_bandit_raid(event_data)
        "caravan_arrival":
            _trigger_caravan_arrival(event_data)
        "faction_war":
            _trigger_faction_war(event_data)
        _:
            print("Unknown event type: " + event_type)


func _trigger_bandit_raid(event_data: Dictionary) -> void:
    var target_settlement = event_data.get("target_settlement")
    if target_settlement and target_settlement.has_method("trigger_crime_event"):
        target_settlement.trigger_crime_event()


func _trigger_caravan_arrival(event_data: Dictionary) -> void:
    var target_settlement = event_data.get("target_settlement")
    if target_settlement and target_settlement.has_method("add_resource"):
        target_settlement.add_resource("trade_goods", 100)


func _trigger_faction_war(event_data: Dictionary) -> void:
    var faction_manager = get_tree().get_first_node_in_group("faction_manager")
    if faction_manager and faction_manager.has_method("declare_war"):
        var faction1 = event_data.get("faction1")
        var faction2 = event_data.get("faction2")
        faction_manager.declare_war(faction1, faction2)


func is_position_in_world_bounds(pos: Vector3) -> bool:
    if world_generator and world_generator.has_method("is_position_in_world_bounds"):
        return world_generator.is_position_in_world_bounds(pos)
    return true