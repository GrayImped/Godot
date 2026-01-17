class_name SimulationManager
extends Node

signal entity_lod_changed(entity: Node, old_lod: int, new_lod: int)
signal simulation_tick(lod_level: int)  # Emits for both LOD levels

@export var simulation_enabled := true
@export var bubble_radius := 100.0  # Distance for full simulation
@export var medium_lod_radius := 300.0  # Distance for medium LOD
@export var simulation_tick_rate := 0.1  # Seconds between simulation updates
@export var abstract_update_rate := 5.0  # Seconds between abstract simulation updates

enum LODLevel {
    FULL = 0,      # Full physics, animation, AI - inside bubble
    MEDIUM = 1,    # Simplified physics, basic AI - medium distance
    ABSTRACT = 2,  # Statistical simulation only - far distance
    FROZEN = 3     # Completely frozen - very far distance
}

var player: Node
var tracked_entities := {}  # Dictionary of entities and their LOD states
var abstract_simulations := {}  # Distant simulation states
var simulation_timer: Timer
var abstract_simulation_timer: Timer


func _ready() -> void:
    # Create simulation timers
    simulation_timer = Timer.new()
    simulation_timer.wait_time = simulation_tick_rate
    simulation_timer.autostart = true
    simulation_timer.timeout.connect(_on_simulation_tick)
    add_child(simulation_timer)
    
    abstract_simulation_timer = Timer.new()
    abstract_simulation_timer.wait_time = abstract_update_rate
    abstract_simulation_timer.autostart = true
    abstract_simulation_timer.timeout.connect(_on_abstract_simulation_tick)
    add_child(abstract_simulation_timer)
    
    # Find player
    find_player()
    
    # Start tracking entities
    initialize_entity_tracking()


func _process(delta: float) -> void:
    if not simulation_enabled:
        return
    
    if not is_instance_valid(player):
        find_player()
        return
    
    update_lod_states()


func find_player() -> void:
    player = get_tree().get_first_node_in_group("player")
    if player:
        print("SimulationManager: Player found: ", player.name)
    else:
        push_warning("SimulationManager: Player not found!")


func initialize_entity_tracking() -> void:
    # Find all entities that can have LOD
    var lod_entities := get_tree().get_nodes_in_group("lod_entities")
    
    for entity in lod_entities:
        if is_instance_valid(entity) and entity.has_method("get_lod_state"):
            tracked_entities[entity] = {
                "current_lod": LODLevel.FROZEN,
                "last_position": entity.global_transform.origin if entity is Node3D else Vector2.ZERO,
                "distance": INF,
                "entity_type": get_entity_type(entity),
                "abstract_state": create_abstract_state(entity)
            }


func get_entity_type(entity: Node) -> String:
    if entity.is_in_group("npc"):
        return "npc"
    elif entity.is_in_group("animal"):
        return "animal"
    elif entity.is_in_group("caravan"):
        return "caravan"
    elif entity.is_in_group("army"):
        return "army"
    elif entity.is_in_group("resource_node"):
        return "resource_node"
    else:
        return "generic"


func get_lod_state(entity: Node) -> LODLevel:
    if tracked_entities.has(entity):
        return tracked_entities[entity].current_lod
    return LODLevel.FROZEN


func update_lod_states() -> void:
    var player_pos := get_player_position()
    
    for entity in tracked_entities.keys():
        if not is_instance_valid(entity):
            tracked_entities.erase(entity)
            continue
        
        var entity_pos := get_entity_position(entity)
        var distance := player_pos.distance_to(entity_pos)
        
        tracked_entities[entity].distance = distance
        tracked_entities[entity].last_position = entity_pos
        
        var new_lod := calculate_lod_level(distance)
        var current_lod := tracked_entities[entity].current_lod
        
        if new_lod != current_lod:
            set_entity_lod(entity, new_lod, current_lod)


func get_player_position() -> Vector3:
    if player and player is Node3D:
        return player.global_transform.origin
    return Vector3.ZERO


func get_entity_position(entity: Node) -> Vector3:
    if entity is Node3D:
        return entity.global_transform.origin
    elif entity is Node2D:
        return Vector3(entity.global_position.x, entity.global_position.y, 0)
    return Vector3.ZERO


func calculate_lod_level(distance: float) -> LODLevel:
    if distance <= bubble_radius:
        return LODLevel.FULL
    elif distance <= medium_lod_radius:
        return LODLevel.MEDIUM
    elif distance <= bubble_radius * 10:
        return LODLevel.ABSTRACT
    else:
        return LODLevel.FROZEN


func set_entity_lod(entity: Node, new_lod: int, old_lod: int) -> void:
    tracked_entities[entity].current_lod = new_lod
    
    # Notify entity of LOD change
    if entity.has_method("on_lod_changed"):
        entity.on_lod_changed(old_lod, new_lod)
    
    # Apply LOD settings
    match new_lod:
        LODLevel.FULL:
            enable_full_simulation(entity)
        LODLevel.MEDIUM:
            enable_medium_simulation(entity)
        LODLevel.ABSTRACT:
            enable_abstract_simulation(entity)
        LODLevel.FROZEN:
            disable_simulation(entity)
    
    entity_lod_changed.emit(entity, old_lod, new_lod)


func enable_full_simulation(entity: Node) -> void:
    # Enable all components
    if entity.has_method("set_physics_enabled"):
        entity.set_physics_enabled(true)
        
    if entity.has_method("set_ai_enabled"):
        entity.set_ai_enabled(true)
    
    if entity.has_method("set_animations_enabled"):
        entity.set_animations_enabled(true)
    
    # Show visuals
    if entity is Node3D:
        entity.visible = true
    elif entity.has_method("set_visible"):
        entity.set_visible(true)
    
    # Remove from abstract simulation if present
    var entity_key := get_entity_key(entity)
    if abstract_simulations.has(entity_key):
        abstract_simulations.erase(entity_key)


func enable_medium_simulation(entity: Node) -> void:
    # Enable basic physics and AI
    if entity.has_method("set_physics_enabled"):
        entity.set_physics_enabled(true)
    
    if entity.has_method("set_ai_enabled"):
        entity.set_ai_enabled(true)
    
    # Reduced animation
    if entity.has_method("set_animations_enabled"):
        entity.set_animations_enabled(false)
    
    # Show but simplified
    if entity is Node3D:
        entity.visible = true
    elif entity.has_method("set_visible"):
        entity.set_visible(true)
    
    # Remove from abstract simulation
    var entity_key := get_entity_key(entity)
    if abstract_simulations.has(entity_key):
        abstract_simulations.erase(entity_key)


func enable_abstract_simulation(entity: Node) -> void:
    # Disable all real-time simulation
    if entity.has_method("set_physics_enabled"):
        entity.set_physics_enabled(false)
    
    if entity.has_method("set_ai_enabled"):
        entity.set_ai_enabled(false)
    
    if entity.has_method("set_animations_enabled"):
        entity.set_animations_enabled(false)
    
    # Hide entity
    if entity is Node3D:
        entity.visible = false
    elif entity.has_method("set_visible"):
        entity.set_visible(false)
    
    # Add to abstract simulation
    var entity_key := get_entity_key(entity)
    if not abstract_simulations.has(entity_key):
        abstract_simulations[entity_key] = tracked_entities[entity].abstract_state


func disable_simulation(entity: Node) -> void:
    # Completely freeze entity
    if entity.has_method("set_physics_enabled"):
        entity.set_physics_enabled(false)
    
    if entity.has_method("set_ai_enabled"):
        entity.set_ai_enabled(false)
    
    if entity.has_method("set_animations_enabled"):
        entity.set_animations_enabled(false)
    
    # Hide entity
    if entity is Node3D:
        entity.visible = false
    elif entity.has_method("set_visible"):
        entity.set_visible(false)
    
    # Remove from abstract simulation
    var entity_key := get_entity_key(entity)
    if abstract_simulations.has(entity_key):
        abstract_simulations.erase(entity_key)


func get_entity_key(entity: Node) -> String:
    return str(entity.get_instance_id())


func create_abstract_state(entity: Node) -> Dictionary:
    var state := {
        "type": get_entity_type(entity),
        "start_position": get_entity_position(entity),
        "target_position": get_entity_position(entity),
        "velocity": Vector3.ZERO,
        "health": 100,
        "inventory": [],
        "faction": "",
        "activity": "idle",
        "last_update": Time.get_unix_time_from_system()
    }
    
    # Add type-specific data
    if entity.has_method("get_abstract_state_data"):
        var extra_data := entity.get_abstract_state_data()
        for key in extra_data:
            state[key] = extra_data[key]
    
    return state


func _on_simulation_tick() -> void:
    # Update full simulation entities
    for entity in tracked_entities.keys():
        if tracked_entities[entity].current_lod == LODLevel.FULL:
            if entity.has_method("simulation_update"):
                entity.simulation_update(simulation_tick_rate)
    
    # Emit global tick signal
    simulation_tick.emit(LODLevel.FULL)


func _on_abstract_simulation_tick() -> void:
    # Update abstract simulations
    for entity_key in abstract_simulations.keys():
        update_abstract_simulation(entity_key, abstract_simulations[entity_key])
    
    # Update distant world events
    update_distant_world_simulation()
    
    # Emit abstract tick signal
    simulation_tick.emit(LODLevel.ABSTRACT)


func update_abstract_simulation(entity_key: String, state: Dictionary) -> void:
    var current_time := Time.get_unix_time_from_system()
    var delta_time := current_time - state.last_update
    
    # Update position based on activity
    match state.activity:
        "patrolling":
            update_abstract_patrol(entity_key, state, delta_time)
        "caravan":
            update_abstract_caravan(entity_key, state, delta_time)
        "army":
            update_abstract_army(entity_key, state, delta_time)
        "migration":
            update_abstract_migration(entity_key, state, delta_time)
        _:
            update_abstract_idle(entity_key, state, delta_time)
    
    state.last_update = current_time


func update_abstract_patrol(entity_key: String, state: Dictionary, delta_time: float) -> void:
    # Move in patrol pattern
    var patrol_radius := 500.0
    var patrol_speed := 2.0
    
    # Simple circular patrol
    var angle := delta_time * patrol_speed * 0.1
    var offset := Vector3(cos(angle) * patrol_radius, 0, sin(angle) * patrol_radius)
    state.target_position = state.start_position + offset


func update_abstract_caravan(entity_key: String, state: Dictionary, delta_time: float) -> void:
    # Move towards destination
    var move_speed := 5.0
    var direction := (state.target_position - state.start_position).normalized()
    var distance := state.target_position.distance_to(state.start_position)
    
    if distance > 10.0:
        state.start_position += direction * move_speed * delta_time
    else:
        # Reached destination, generate new one
        generate_new_caravan_destination(state)


func generate_new_caravan_destination(state: Dictionary) -> void:
    var angle := randf() * 2 * PI
    var distance := randf_range(1000, 3000)
    state.target_position = state.start_position + Vector3(cos(angle) * distance, 0, sin(angle) * distance)


func update_abstract_army(entity_key: String, state: Dictionary, delta_time: float) -> void:
    # Army movement logic - similar to caravan but more tactical
    update_abstract_caravan(entity_key, state, delta_time)
    
    // Check for battles
    check_abstract_battles(state)


func check_abstract_battles(state: Dictionary) -> void:
    // Check for nearby enemy armies
    for other_key in abstract_simulations.keys():
        if other_key == str(state).hash():
            continue
        
        var other_state := abstract_simulations[other_key]
        if other_state.faction != state.faction and other_state.faction != "":
            var distance := state.target_position.distance_to(other_state.target_position)
            
            if distance < 200.0:  # Battle range
                resolve_abstract_battle(state, other_state)


func resolve_abstract_battle(state1: Dictionary, state2: Dictionary) -> void:
    // Simple battle resolution
    var power1 := calculate_army_power(state1)
    var power2 := calculate_army_power(state2)
    
    if power1 > power2:
        state2.health = 0  # Army defeated
    else:
        state1.health = 0  # Army defeated


func calculate_army_power(state: Dictionary) -> float:
    return state.get("troop_count", 50) * state.get("morale", 0.5)


func update_abstract_migration(entity_key: String, state: Dictionary, delta_time: float) -> void:
    // Animal migration patterns
    var migration_speed := 3.0
    var direction := (state.target_position - state.start_position).normalized()
    
    state.start_position += direction * migration_speed * delta_time
    
    // Occasionally change direction
    if randf() < 0.01:  # 1% chance per update
        var angle := randf_range(-PI/4, PI/4)
        var new_direction := direction.rotated(Vector3.UP, angle)
        state.target_position = state.start_position + new_direction * 1000


func update_abstract_idle(entity_key: String, state: Dictionary, delta_time: float) -> void:
    // Occasional random movement
    if randf() < 0.05:  # 5% chance to move
        var angle := randf() * 2 * PI
        var distance := randf_range(50, 200)
        state.target_position = state.start_position + Vector3(cos(angle) * distance, 0, sin(angle) * distance)


func update_distant_world_simulation() -> void:
    // Handle faction relationships, economy, weather, etc.
    update_faction_relationships()
    update_global_economy()
    update_weather_systems()


func update_faction_relationships() -> void:
    var faction_manager = get_tree().get_first_node_in_group("faction_manager")
    if faction_manager and faction_manager.has_method("update_relationships"):
        faction_manager.update_relationships(abstract_update_rate)


func update_global_economy() -> void:
    var economy_manager = get_tree().get_first_node_in_group("economy_manager")
    if economy_manager and economy_manager.has_method("update_market"):
        economy_manager.update_market(abstract_update_rate)


func update_weather_systems() -> void:
    var weather_manager = get_tree().get_first_node_in_group("weather_manager")
    if weather_manager and weather_manager.has_method("update_weather"):
        weather_manager.update_weather(abstract_update_rate)


func add_entity(entity: Node) -> void:
    if not tracked_entities.has(entity):
        tracked_entities[entity] = {
            "current_lod": LODLevel.FROZEN,
            "last_position": get_entity_position(entity),
            "distance": INF,
            "entity_type": get_entity_type(entity),
            "abstract_state": create_abstract_state(entity)
        }


func remove_entity(entity: Node) -> void:
    if tracked_entities.has(entity):
        var entity_key := get_entity_key(entity)
        if abstract_simulations.has(entity_key):
            abstract_simulations.erase(entity_key)
        tracked_entities.erase(entity)


func get_entities_in_lod(lod_level: int) -> Array:
    var entities := []
    
    for entity in tracked_entities.keys():
        if tracked_entities[entity].current_lod == lod_level:
            entities.append(entity)
    
    return entities


func set_bubble_radius(radius: float) -> void:
    bubble_radius = radius
    update_lod_states()


func get_simulation_stats() -> Dictionary:
    var stats := {
        "total_entities": tracked_entities.size(),
        "full_lod_entities": 0,
        "medium_lod_entities": 0,
        "abstract_entities": 0,
        "frozen_entities": 0,
        "abstract_simulations": abstract_simulations.size()
    }
    
    for entity_data in tracked_entities.values():
        match entity_data.current_lod:
            LODLevel.FULL:
                stats.full_lod_entities += 1
            LODLevel.MEDIUM:
                stats.medium_lod_entities += 1
            LODLevel.ABSTRACT:
                stats.abstract_entities += 1
            LODLevel.FROZEN:
                stats.frozen_entities += 1
    
    return stats


func get_abstract_state(entity_key: String) -> Dictionary:
    return abstract_simulations.get(entity_key, {})


func update_abstract_state(entity_key: String, new_state: Dictionary) -> void:
    if abstract_simulations.has(entity_key):
        abstract_simulations[entity_key] = new_state