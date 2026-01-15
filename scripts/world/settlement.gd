class_name Settlement
extends EntityBase

signal settlement_updated()
signal zone_created(zone: Zone)
signal zone_removed(zone: Zone)
signal economy_updated(economy_data: Dictionary)
signal crime_event(crime_type: String, perpetrator: EntityBase, victim: Variant)

@export var settlement_name: String = "Unnamed Settlement"
@export var population: int = 0
@export var settlement_type: String = "village"  # village, town, city
@export var wealth_level: int = 1  # 1-5 scale
@export var faction_id: String = "neutral"
@export var protected_by_faction: bool = true

@export_group("Economy")
@export var tax_rate: float = 0.1
@export var trade_tax_rate: float = 0.05
@export var market_stability: float = 1.0
@export var average_price_modifier: float = 1.0

@export_group("Security")
@export var guard_count: int = 5
@export var patrol_radius: float = 100.0
@export var crime_rate: float = 0.05
@export var law_enforcement_strength: float = 0.7

@export_group("Resources")
@export var food_supply: int = 1000
@export var water_supply: int = 1000
@export var max_storage_capacity: int = 5000

var zones := {}  # Dictionary of zone_type -> Zone
var buildings := []  # Array of building references
var residents := []  // NPC inhabitants
var visitors := []   // Temporary visitors
var market_inventories := {}  // item_id -> market data
var recent_crimes := []  // Recent crime events
var economy_history := []  // Track economic changes

var settlement_bounds: AABB
var is_player_met := false


enum ZoneType {
	RESIDENTIAL,
	COMMERCIAL,
	INDUSTRIAL,
	MARKET,
	GARRISON,
	SLUMS
}


func _ready() -> void:
	entity_id = settlement_name.to_lower().replace(" ", "_")
	entity_name = settlement_name
	
	add_to_group("settlements")
	add_to_group("interactable")
	
	initialize_zones()
	setup_market()
	setup_patrol_routes()
	
	# Start economy simulation
	start_economy_simulation()
	
	print("Settlement initialized: " + settlement_name + " (Faction: " + faction_id + ")")


func initialize_zones() -> void:
	# Create default zones based on settlement type
	match settlement_type:
		"village":
			create_zone(ZoneType.RESIDENTIAL, "Residential District", Vector3(0, 0, 0), 30.0)
			create_zone(ZoneType.MARKET, "Market Square", Vector3(20, 0, 20), 15.0)
			guard_count = 2
		"town":
			create_zone(ZoneType.RESIDENTIAL, "Residential Quarter", Vector3(-20, 0, 0), 40.0)
			create_zone(ZoneType.COMMERCIAL, "Trade District", Vector3(20, 0, 0), 35.0)
			create_zone(ZoneType.MARKET, "Central Market", Vector3(0, 0, 20), 20.0)
			create_zone(ZoneType.GARRISON, "Garrison", Vector3(0, 0, -20), 25.0)
			guard_count = 8
		"city":
			create_zone(ZoneType.RESIDENTIAL, "Upper District", Vector3(-30, 0, 0), 50.0)
			create_zone(ZoneType.COMMERCIAL, "Merchant Quarter", Vector3(30, 0, 0), 60.0)
			create_zone(ZoneType.INDUSTRIAL, "Industrial Zone", Vector3(0, 0, 30), 70.0)
			create_zone(ZoneType.MARKET, "Grand Bazaar", Vector3(0, 0, 0), 40.0)
			create_zone(ZoneType.GARRISON, "City Barracks", Vector3(0, 0, -30), 35.0)
			create_zone(ZoneType.SLUMS, "Lower Quarter", Vector3(-50, 0, -50), 45.0)
			guard_count = 20
		_:
			create_zone(ZoneType.RESIDENTIAL, "Settlement", Vector3(0, 0, 0), 25.0)


func create_zone(zone_type: ZoneType, zone_name: String, position: Vector3, radius: float) -> Zone:
	var zone := Zone.new()
	zone.zone_type = zone_type
	zone.zone_name = zone_name
	zone.position = position
	zone.radius = radius
	zone.settlement = self
	
	zones[zone_type] = zone
	zone_created.emit(zone)
	
	return zone


func setup_market() -> void:
	# Initialize market data for all items
	var data_manager = get_node_or_null("/root/DataManager")
	if data_manager:
		for item_id in data_manager.item_definitions.keys():
			var base_price := data_manager.get_item_value(item_id)
			
			market_inventories[item_id] = {
				"item_id": item_id,
				"base_price": base_price,
				"current_price": base_price * average_price_modifier,
				"supply": randi_range(10, 50),
				"demand": 10,
				"price_history": [base_price],
				"last_updated": Time.get_unix_time_from_system()
			}


func setup_patrol_routes() -> void:
	// Create patrol waypoints for guards
	if guard_count <= 0:
		return
	
	for i in range(guard_count):
		var angle := (i / float(guard_count)) * 2 * PI
		var patrol_pos := global_transform.origin + Vector3(cos(angle) * patrol_radius, 0, sin(angle) * patrol_radius)
		
		var patrol_guard := create_patrol_guard(patrol_pos)
		if patrol_guard:
			add_child(patrol_guard)


func create_patrol_guard(patrol_position: Vector3) -> Node:
	// Create guard NPC with patrol behavior
	var guard_scene := preload("res://scenes/entities/npc.tscn")
	var guard := guard_scene.instantiate()
	
	guard.entity_name = "Guard"
	guard.faction_id = faction_id
	guard.global_position = patrol_position
	
	// Assign patrol AI
	if guard.has_node("AI"):
		var ai = guard.get_node("AI")
		ai.add_task_to_queue(ai.create_move_task(patrol_position))
	
	return guard


func start_economy_simulation() -> void:
	// Simulate economy every 30 seconds
	var economy_timer := Timer.new()
	economy_timer.wait_time = 30.0
	economy_timer.autostart = true
	economy_timer.timeout.connect(_on_economy_simulation_tick)
	add_child(economy_timer)


func _on_economy_simulation_tick() -> void:
	update_market_dynamics()
	update_resource_consumption()
	update_population_needs()
	simulate_crime()
	update_security_level()
	
	settlement_updated.emit()
	economy_updated.emit(get_economy_data())


func update_market_dynamics() -> void:
	// Update prices based on supply/demand
	for item_id in market_inventories.keys():
		var market_data := market_inventories[item_id]
		
		// Price adjustment based on supply/demand ratio
		var supply_demand_ratio := market_data.supply / float(max(1, market_data.demand))
		var price_adjustment := 1.0 / (supply_demand_ratio + 0.5)
		
		// Add some random fluctuation
		price_adjustment *= (1.0 + randf_range(-0.1, 0.1))
		
		// Apply settlement wealth modifier
		var wealth_factor := 0.5 + (wealth_level / 5.0) * 1.5
		
		market_data.current_price = market_data.base_price * price_adjustment * average_price_modifier * wealth_factor
		market_data.price_history.append(market_data.current_price)
		
		// Keep history reasonable
		if market_data.price_history.size() > 100:
			market_data.price_history.pop_front()
		
		// Slowly restore supply/demand balance
		market_data.supply = lerp(market_data.supply, market_data.demand, 0.1)
		
		market_data.last_updated = Time.get_unix_time_from_system()


func update_resource_consumption() -> void:
	// Consume food and water based on population
	var food_consumption := population * 2
	var water_consumption := population * 3
	
	food_supply -= food_consumption
	water_supply -= water_consumption
	
	// Replenish from local production
	var local_production := calculate_local_production()
	food_supply += local_production.food
	water_supply += local_production.water
	
	// Clamp supplies
	food_supply = clamp(food_supply, 0, max_storage_capacity)
	water_supply = clamp(water_supply, 0, max_storage_capacity)
	
	// Shortage affects market stability
	if food_supply < population * 10 or water_supply < population * 10:
		market_stability *= 0.95
	else:
		market_stability = min(1.0, market_stability * 1.02)


func calculate_local_production() -> Dictionary:
	var total_production := {"food": 0, "water": 0}
	
	// Check for farms and wells in the settlement
	var production_facilities := get_production_facilities()
	
	for facility in production_facilities:
		if facility is ProductionFacility:
			for output_item in facility.output_inventory:
				var item_id := output_item.get("id")
				var quantity := output_item.get("quantity", 0)
				
				if item_id.contains("food"):
					total_production.food += quantity
				elif item_id.contains("water"):
					total_production.water += quantity
	
	return total_production


func update_population_needs() -> void:
	// Population change based on resources and security
	var base_happiness := market_stability * 0.5 + law_enforcement_strength * 0.5
	
	if food_supply < population * 5 or water_supply < population * 5:
		base_happiness *= 0.5  // Severe shortage
	
	// Population growth/decay
	if base_happiness > 0.7:
		// Happy settlement grows slowly
		population = int(population * (1.0 + 0.01 * base_happiness))
	elif base_happiness < 0.3:
		// Unhappy settlement loses population
		population = max(1, int(population * (1.0 - 0.02 * (1.0 - base_happiness))))


func simulate_crime() -> void:
	if not protected_by_faction or guard_count == 0:
		return
	
	// Base crime rate modified by security and wealth
	var actual_crime_rate := crime_rate * (1.0 - law_enforcement_strength)
	actual_crime_rate *= (1.0 + wealth_level * 0.2)  // Wealthier = more crime
	
	if randf() < actual_crime_rate * 0.1:  // Daily crime chance
		trigger_crime_event()


func trigger_crime_event() -> void:
	var crime_types := ["theft", "assault", "burglary"]
	var crime_type := crime_types[randi_range(0, crime_types.size() - 1)]
	
	// Find random victim (player or NPC)
	var potential_victims := get_tree().get_nodes_in_group("entities")
	var victims_in_settlement := []
	
	for victim in potential_victims:
		if victim is EntityBase and is_entity_in_settlement(victim):
			victims_in_settlement.append(victim)
	
	if victims_in_settlement.is_empty():
		return
	
	var victim := victims_in_settlement[randi_range(0, victims_in_settlement.size() - 1)]
	
	// Find criminal (local NPC with bad faction relations)
	var criminals := get_potential_criminals()
	
	if criminals.is_empty():
		return
	
	var perpetrator := criminals[randi_range(0, criminals.size() - 1)]
	
	// Execute crime
	execute_crime(crime_type, perpetrator, victim)
	
	recent_crimes.append({
		"type": crime_type,
		"perpetrator": perpetrator.entity_name if perpetrator is EntityBase else "Unknown",
		"victim": victim.entity_name if victim is EntityBase else "Unknown",
		"time": Time.get_unix_time_from_system()
	})
	
	crime_event.emit(crime_type, perpetrator, victim)


func execute_crime(crime_type: String, perpetrator: EntityBase, victim: Variant) -> void:
	match crime_type:
		"theft":
			// Steal items from victim
			if victim is EntityBase and not victim.inventory.is_empty():
				var stolen_item := victim.inventory[randi_range(0, victim.inventory.size() - 1)]
				victim.remove_item(stolen_item.id, 1)
				perpetrator.add_item(stolen_item)
				
				// Alert guards
				alert_guards(perpetrator)
				
			"assault":
			// Attack victim
			if victim is EntityBase:
				victim.take_damage(randi_range(10, 30), "assault")
				alert_guards(perpetrator)
				
			"burglary":
			// Steal from settlement storage
			var storage_items := get_settlement_storage()
			if not storage_items.is_empty():
				var stolen_good := storage_items[randi_range(0, storage_items.size() - 1)]
				remove_from_settlement_storage(stolen_good.id, randi_range(1, 3))
				perpetrator.add_item(stolen_good)


func is_entity_in_settlement(entity: EntityBase) -> bool:
	if settlement_bounds.has_point(entity.global_transform.origin):
		return true
	
	// Check distance to center
	var distance := entity.global_transform.origin.distance_to(global_transform.origin)
	return distance < 200.0  // Settlement influence radius


func get_potential_criminals() -> Array:
	var criminals := []
	var all_npcs := get_tree().get_nodes_in_group("npc")
	
	for npc in all_npcs:
		if npc is EntityBase and npc.faction_id != faction_id and is_entity_in_settlement(npc):
			// Check if hostile to settlement faction
			var faction_manager = get_tree().get_first_node_in_group("faction_manager")
			if faction_manager and faction_manager.has_method("get_relationship"):
				var relations := faction_manager.get_relationship(npc.faction_id, faction_id)
				if relations < -30:  // Hostile
					criminals.append(npc)
	
	return criminals


func alert_guards(perpetrator: EntityBase) -> void:
	// Alert nearby guards to the crime
	var guards := get_tree().get_nodes_in_group("guards")
	
	for guard in guards:
		if guard is EntityBase and guard.has_node("AI"):
			var ai = guard.get_node("AI")
			var distance := guard.global_transform.origin.distance_to(perpetrator.global_transform.origin)
			
			if distance < 100.0:  // Alert range
				// Add combat task against perpetrator
				if ai.has_method("create_combat_task"):
					var combat_task := ai.create_combat_task(perpetrator)
					ai.add_task_to_queue(combat_task)


func update_security_level() -> void:
	// Law enforcement strength affects crime prevention
	var guard_effectiveness := guard_count * 10.0 / max(1, population)
	law_enforcement_strength = clamp(guard_effectiveness, 0.0, 1.0)


func get_production_facilities() -> Array:
	// Find all production facilities within settlement bounds
	var facilities := []
	var all_facilities := get_tree().get_nodes_in_group("production_facilities")
	
	for facility in all_facilities:
		if facility is ProductionFacility and settlement_bounds.has_point(facility.global_transform.origin):
			facilities.append(facility)
	
	return facilities


func get_settlement_storage() -> Array:
	// Gather items from all production facilities
	var all_items := []
	var facilities := get_production_facilities()
	
	for facility in facilities:
		if facility is ProductionFacility:
			all_items.append_array(facility.output_inventory)
	
	return all_items


func remove_from_settlement_storage(item_id: String, quantity: int) -> void:
	var facilities := get_production_facilities()
	var remaining := quantity
	
	for facility in facilities:
		if facility is ProductionFacility:
			if facility.take_item_from_output(item_id, remaining):
				return
			remaining -= facility.get_item_count(item_id)


func get_economy_data() -> Dictionary:
	return {
		"name": settlement_name,
		"population": population,
		"wealth_level": wealth_level,
		"market_stability": market_stability,
		"food_supply": food_supply,
		"water_supply": water_supply,
		"tax_rate": tax_rate,
		"crime_rate": crime_rate,
		"law_enforcement_strength": law_enforcement_strength,
		"average_price_modifier": average_price_modifier,
		"patrol_radius": patrol_radius,
		"guard_count": guard_count
	}


func get_market_prices() -> Dictionary:
	var prices := {}
	
	for item_id in market_inventories.keys():
		var market_data := market_inventories[item_id]
		prices[item_id] = market_data.current_price
	
	return prices


func get_item_price(item_id: String) -> int:
	if market_inventories.has(item_id):
		return int(market_inventories[item_id].current_price)
	
	// Fallback to base price
	var data_manager = get_node_or_null("/root/DataManager")
	if data_manager:
		return data_manager.get_item_value(item_id)
	
	return 1


func buy_item(item_id: String, quantity: int, buyer: EntityBase) -> bool:
	var price_per_item := get_item_price(item_id)
	var total_cost := price_per_item * quantity
	
	// Check if buyer can afford
	if buyer.has_method("get_money") and buyer.get_money() < total_cost:
		return false
	
	// Check if settlement has enough supply
	if market_inventories.has(item_id):
		if market_inventories[item_id].supply < quantity:
			return false
	
	// Process transaction
	if buyer.has_method("remove_money"):
		buyer.remove_money(total_cost)
	
	// Create item for buyer
	var item_data := {
		"id": item_id,
		"quantity": quantity,
		"quality": randi_range(30, 100)
	}
	
	if buyer.has_method("add_item"):
		buyer.add_item(item_data)
	
	// Update settlement inventory
	if market_inventories.has(item_id):
		market_inventories[item_id].supply -= quantity
		
		// Adjust demand
		market_inventories[item_id].demand += quantity * 0.5
	
	return true


func sell_item(item_id: String, quantity: int, seller: EntityBase) -> bool:
	var price_per_item := get_item_price(item_id)
	var total_value := int(price_per_item * quantity * (1.0 - trade_tax_rate))
	
	// Check if seller has items
	if seller.has_method("has_item") and not seller.has_item(item_id, quantity):
		return false
	
	// Remove items from seller
	if seller.has_method("remove_item"):
		seller.remove_item(item_id, quantity)
	
	// Give money to seller
	if seller.has_method("add_money"):
		seller.add_money(total_value)
	
	// Update settlement inventory
	if market_inventories.has(item_id):
		market_inventories[item_id].supply += quantity
		market_inventories[item_id].demand = max(1, market_inventories[item_id].demand - quantity * 0.3)
	
	return true


func update_resident_count() -> void:
	// Count NPCs in settlement
	residents.clear()
	var all_npcs := get_tree().get_nodes_in_group("npc")
	
	for npc in all_npcs:
		if npc is EntityBase and is_entity_in_settlement(npc):
			residents.append(npc)
	
	population = residents.size()


func on_interact(interactor: Node) -> void:
	// Show settlement UI
	var ui_manager = get_tree().get_first_node_in_group("ui_manager")
	if ui_manager and ui_manager.has_method("show_settlement_ui"):
		ui_manager.show_settlement_ui(self, interactor)


func get_save_state() -> Dictionary:
	var state := .get_save_state()
	
	state.merge({
		"settlement_name": settlement_name,
		"population": population,
		"settlement_type": settlement_type,
		"wealth_level": wealth_level,
		"faction_id": faction_id,
		"protected_by_faction": protected_by_faction,
		"tax_rate": tax_rate,
		"trade_tax_rate": trade_tax_rate,
		"market_stability": market_stability,
		"average_price_modifier": average_price_modifier,
		"guard_count": guard_count,
		"patrol_radius": patrol_radius,
		"crime_rate": crime_rate,
		"law_enforcement_strength": law_enforcement_strength,
		"food_supply": food_supply,
		"water_supply": water_supply,
		"max_storage_capacity": max_storage_capacity,
		"market_inventories": market_inventories,
		"recent_crimes": recent_crimes,
		"settlement_bounds": settlement_bounds
	})
	
	return state


func load_state(state_data: Dictionary) -> void:
	.load_state(state_data)
	
	settlement_name = state_data.get("settlement_name", settlement_name)
	population = state_data.get("population", population)
	settlement_type = state_data.get("settlement_type", settlement_type)
	wealth_level = state_data.get("wealth_level", wealth_level)
	faction_id = state_data.get("faction_id", faction_id)
	protected_by_faction = state_data.get("protected_by_faction", protected_by_faction)
	tax_rate = state_data.get("tax_rate", tax_rate)
	trade_tax_rate = state_data.get("trade_tax_rate", trade_tax_rate)
	market_stability = state_data.get("market_stability", market_stability)
	average_price_modifier = state_data.get("average_price_modifier", average_price_modifier)
	guard_count = state_data.get("guard_count", guard_count)
	patrol_radius = state_data.get("patrol_radius", patrol_radius)
	crime_rate = state_data.get("crime_rate", crime_rate)
	law_enforcement_strength = state_data.get("law_enforcement_strength", law_enforcement_strength)
	food_supply = state_data.get("food_supply", food_supply)
	water_supply = state_data.get("water_supply", water_supply)
	max_storage_capacity = state_data.get("max_storage_capacity", max_storage_capacity)
	market_inventories = state_data.get("market_inventories", market_inventories)
	recent_crimes = state_data.get("recent_crimes", recent_crimes)
	settlement_bounds = state_data.get("settlement_bounds", settlement_bounds)
