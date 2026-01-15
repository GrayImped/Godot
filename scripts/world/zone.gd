class_name Zone
extends RefCounted

# Zone management for settlement districts
# Handles zone-specific logic: building placement, population density, production, crime, etc.

enum ZoneType {
	RESIDENTIAL,
	COMMERCIAL,
	INDUSTRIAL,
	MARKET,
	GARRISON,
	SLUMS
}

signal zone_updated()
signal building_added(building: Node)
signal building_removed(building: Node)
signal crime_occurred(crime_type: String, location: Vector3)

var zone_type: ZoneType = ZoneType.RESIDENTIAL
var zone_name: String = "Unnamed Zone"
var position: Vector3 = Vector3.ZERO
var radius: float = 30.0

var settlement: Settlement = null

# Zone statistics
var population: int = 0
var building_count: int = 0
var max_building_capacity: int = 10
var current_crime_rate: float = 0.0
var average_wealth: float = 0.5  // 0-1 scale

# Zone-specific modifiers
var zone_efficiency: float = 1.0
var happiness_modifier: float = 1.0
var crime_modifier: float = 1.0
var production_bonus: float = 0.0

// Zone entities
var buildings := []  // Array of building nodes
var residents := []  // NPCs living in this zone
var facilities := []  // Production facilities in zone
var storage := {}    // Stored resources: item_id -> quantity

// Zone rules and restrictions
var allowed_building_types := []  // Building categories allowed
var max_height: int = 3  // Maximum building height
var density_rating: int = 5  // 1-10 scale


func _init() -> void:
	setup_zone_defaults()


func setup_zone_defaults() -> void:
	# Set default values based on zone type
	match zone_type:
		ZoneType.RESIDENTIAL:
			allowed_building_types = ["house", "apartment", "bunkhouse"]
			happiness_modifier = 1.2
			density_rating = 7
			max_height = 4
			
		ZoneType.COMMERCIAL:
			allowed_building_types = ["shop", "tavern", "inn", "market_stall"]
			zone_efficiency = 1.1
			density_rating = 8
			max_height = 3
			
		ZoneType.INDUSTRIAL:
			allowed_building_types = ["workshop", "forge", "factory", "warehouse"]
			production_bonus = 0.3
			happiness_modifier = 0.7
			crime_modifier = 1.3
			density_rating = 6
			max_height = 2
			
		ZoneType.MARKET:
			allowed_building_types = ["market_stall", "trading_post", "bank"]
			zone_efficiency = 1.15
			density_rating = 9
			max_height = 2
			
		ZoneType.GARRISON:
			allowed_building_types = ["barracks", "armory", "training_ground"]
			crime_modifier = 0.3
			density_rating = 4
			max_height = 2
			
		ZoneType.SLUMS:
			allowed_building_types = ["shack", "tent"]
			happiness_modifier = 0.5
			crime_modifier = 2.0
			average_wealth = 0.2
			density_rating = 10
			max_height = 1


func is_position_in_zone(world_pos: Vector3) -> bool:
	var distance := position.distance_to(world_pos)
	return distance <= radius


func add_building(building: Node) -> bool:
	if not can_add_building(building):
		return false
	
	buildings.append(building)
	building_count += 1
	
	// Check if building is production facility
	if building is ProductionFacility:
		facilities.append(building)
		building.add_to_group("zone_facilities")
	
	building.add_to_group("zone_buildings")
	
	update_zone_stats()
	building_added.emit(building)
	zone_updated.emit()
	
	return true


func can_add_building(building: Node) -> bool:
	// Check building capacity
	if building_count >= max_building_capacity:
		return false
	
	// Check building type
	if building.has_method("get_building_type"):
		var building_type := building.get_building_type()
		if not allowed_building_types.has(building_type):
			return false
	
	// Check height restrictions
	if building.has_method("get_height"):
		var height := building.get_height()
		if height > max_height:
			return false
	
	// Check density
	if building_count >= density_rating:
		return false
	
	return true


func remove_building(building: Node) -> void:
	var index := buildings.find(building)
	if index >= 0:
		buildings.remove_at(index)
		building_count -= 1
		
		if building is ProductionFacility:
			facilities.erase(building)
		
		update_zone_stats()
		building_removed.emit(building)
		zone_updated.emit()


func add_resident(npc: EntityBase) -> void:
	if not residents.has(npc):
		residents.append(npc)
		population += 1
		update_zone_stats()
		zone_updated.emit()


func remove_resident(npc: EntityBase) -> void:
	var index := residents.find(npc)
	if index >= 0:
		residents.remove_at(index)
		population = max(0, population - 1)
		update_zone_stats()
		zone_updated.emit()


func add_resource(item_id: String, quantity: int) -> void:
	if not storage.has(item_id):
		storage[item_id] = 0
	
	storage[item_id] += quantity
	zone_updated.emit()


func remove_resource(item_id: String, quantity: int) -> int:
	if not storage.has(item_id):
		return 0
	
	var available := storage[item_id]
	var taken := min(available, quantity)
	
	storage[item_id] -= taken
	if storage[item_id] <= 0:
		storage.erase(item_id)
	
	zone_updated.emit()
	return taken


func has_resource(item_id: String, quantity: int) -> bool:
	if not storage.has(item_id):
		return false
	
	return storage[item_id] >= quantity


func get_resource_count(item_id: String) -> int:
	return storage.get(item_id, 0)


func update_zone_stats() -> void:
	// Recalculate zone statistics
	calculate_population()
	calculate_average_wealth()
	calculate_crime_rate()
	update_zone_efficiency()


func calculate_population() -> void:
	// Count residents and building capacity
	var resident_count := residents.size()
	var building_capacity := 0
	
	for building in buildings:
		if building.has_method("get_resident_capacity"):
			building_capacity += building.get_resident_capacity()
	
	// Population is min of residents and capacity
	population = min(resident_count, building_capacity)


func calculate_average_wealth() -> void:
	if residents.is_empty():
		average_wealth = 0.5
		return
	
	var total_wealth := 0.0
	
	for resident in residents:
		if resident is EntityBase:
			// Estimate wealth from inventory value
			var inventory_value := calculate_inventory_value(resident)
			total_wealth += inventory_value
	
	average_wealth = clamp(total_wealth / residents.size() / 1000.0, 0.0, 1.0)


func calculate_inventory_value(entity: EntityBase) -> float:
	var total_value := 0.0
	var data_manager = get_node_or_null("/root/DataManager")
	
	if data_manager:
		for item in entity.inventory:
			var item_value := data_manager.get_item_value(item.get("id", ""))
			total_value += item_value * item.get("quantity", 1)
	
	return total_value


func calculate_crime_rate() -> void:
	// Base crime rate modified by zone-specific factors
	var base_crime_rate := settlement.crime_rate
	
	// Modify by zone type
	var crime_multiplier := crime_modifier
	
	// Wealth disparity increases crime
	if zone_type == ZoneType.SLUMS and settlement.average_wealth > 0.6:
		crime_multiplier *= 1.5
	
	// Density affects crime
	var density_factor := building_count / float(max(1, max_building_capacity))
	crime_multiplier *= (1.0 + density_factor * 0.5)
	
	// Law enforcement reduces crime
	var security_factor := settlement.law_enforcement_strength
	crime_multiplier *= (1.0 - security_factor * 0.7)
	
	current_crime_rate = base_crime_rate * crime_multiplier


func update_zone_efficiency() -> void:
	// Base efficiency
	var efficiency := 1.0
	
	// Population effect (crowding)
	if building_count > 0:
		var occupancy_rate := population / float(building_count * 3)  // Assume 3 people per building average
		efficiency *= clamp(1.0 - (occupancy_rate - 1.0) * 0.3, 0.5, 1.2)
	
	// Maintenance effect
	var avg_building_condition := calculate_average_building_condition()
	efficiency *= avg_building_condition
	
	// Zone-specific bonuses
	efficiency *= zone_efficiency
	efficiency *= (1.0 + production_bonus)
	
	zone_efficiency = efficiency


func calculate_average_building_condition() -> float:
	if buildings.is_empty():
		return 1.0
	
	var total_condition := 0.0
	
	for building in buildings:
		if building.has_method("get_condition"):
			total_condition += building.get_condition()
		else:
			total_condition += 1.0  // Assume perfect condition if no method
	
	return total_condition / buildings.size()


func simulate_zone_activity(delta: float) -> void:
	// Simulate daily zone activities
	
	// Production facilities work
	for facility in facilities:
		if facility is ProductionFacility:
			facility.facility_efficiency *= zone_efficiency
	
	// Resource consumption
	consume_resources(delta)
	
	// Generate income/taxes
	generate_zone_income(delta)
	
	// Random events
	if randf() < current_crime_rate * delta:
		simulate_crime_event()


cConsume_resources(delta: float) -> void:
	// Consume food and water based on population
	var food_consumption := population * delta * 0.01  // Scaled by delta
	var water_consumption := population * delta * 0.015
	
	// Take from storage first
	var food_from_storage := remove_resource("food", int(food_consumption))
	var water_from_storage := remove_resource("water", int(water_consumption))
	
	// Shortfall affects happiness
	if food_from_storage < food_consumption or water_from_storage < water_consumption:
		happiness_modifier *= 0.95
	
	// Update settlement resources
	if settlement:
		settlement.food_supply -= int(food_consumption - food_from_storage)
		settlement.water_supply -= int(water_consumption - water_from_storage)


generate_zone_income(delta: float) -> void:
	// Generate income from zone activities
	var income := 0.0
	
	match zone_type:
		ZoneType.COMMERCIAL:
			// Shops generate income
			income += building_count * 10.0 * delta * zone_efficiency
			
		ZoneType.INDUSTRIAL:
			// Factories generate more income but consume resources
			income += building_count * 15.0 * delta * zone_efficiency * (1.0 + production_bonus)
			
		ZoneType.RESIDENTIAL:
			// Residential generates tax income based on population wealth
			income += population * average_wealth * 2.0 * delta
	
	// Add to settlement wealth
	if settlement and income > 0:
		settlement.wealth_level = clamp(settlement.wealth_level + income * 0.001, 1, 5)


func simulate_crime_event() -> void:
	// Find random building or resident to target
	var targets = buildings.duplicate()
	targets.append_array(residents)
	
	if targets.is_empty():
		return
	
	var target := targets[randi_range(0, targets.size() - 1)]
	var target_pos := Vector3.ZERO
	
	if target is Node3D:
		target_pos = target.global_transform.origin
	elif target is EntityBase:
		target_pos = target.global_transform.origin
	
	// Add some random offset
	target_pos += Vector3(randf_range(-5, 5), 0, randf_range(-5, 5))
	
	crime_occurred.emit("random_crime", target_pos)


func get_zone_info() -> Dictionary:
	return {
		"name": zone_name,
		"type": zone_type,
		"population": population,
		"building_count": building_count,
		"capacity": max_building_capacity,
		"efficiency": zone_efficiency,
		"crime_rate": current_crime_rate,
		"average_wealth": average_wealth,
		"happiness_modifier": happiness_modifier,
		"storage_used": get_total_storage_used(),
		"storage_capacity": get_storage_capacity()
	}


func get_total_storage_used() -> int:
	var used := 0
	for quantity in storage.values():
		used += quantity
	return used


func get_storage_capacity() -> int:
	// Each building adds storage capacity
	return building_count * 500 * int(zone_efficiency)


func get_buildings_by_type(building_type: String) -> Array:
	var filtered_buildings := []
	
	for building in buildings:
		if building.has_method("get_building_type"):
			if building.get_building_type() == building_type:
				filtered_buildings.append(building)
	
	return filtered_buildings


func get_resource_output_per_day() -> Dictionary:
	// Calculate resource generation/consumption per day
	var output := {}
	
	for facility in facilities:
		if facility is ProductionFacility:
			for item in facility.output_inventory:
				var item_id := item.get("id")
				var quantity := item.get("quantity", 0)
				
				if not output.has(item_id):
					output[item_id] = 0
				
				output[item_id] += quantity
	
	// Apply zone consumption
	output["food"] = output.get("food", 0) - population * 2
	output["water"] = output.get("water", 0) - population * 3
	
	return output


func can_expand() -> bool:
	// Check if zone can expand (add more buildings)
	return building_count < max_building_capacity


func get_expansion_cost() -> int:
	// Cost to expand zone capacity
	var base_cost := 500
	var expansion_count := int(max_building_capacity / 10) - 1
	
	return base_cost * pow(2, expansion_count)


func expand_zone() -> bool:
	if not can_expand():
		return false
	
	// Deduct expansion cost from settlement wealth
	var cost := get_expansion_cost()
	if settlement.wealth_level * 1000 < cost:
		return false  // Not enough wealth
	
	settlement.wealth_level -= cost / 1000.0
	max_building_capacity += 5
	
	zone_updated.emit()
	return true


// Pathfinding and navigation

func get_random_point_in_zone() -> Vector3:
	var angle := randf() * 2 * PI
	var distance := randf() * radius
	
	return position + Vector3(cos(angle) * distance, 0, sin(angle) * distance)