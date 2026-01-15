class_name WorldGenerator
extends Node

signal chunk_generated(chunk_coords: Vector2i, chunk: Node)
signal generation_progress(current: int, total: int)

@export var world_seed: int = 0
@export var chunk_size: int = 100
@export var world_size_chunks: Vector2i = Vector2i(10, 10)
@export var generation_height: float = 0.0
@export var noise_octaves: int = 4
@export var noise_persistence: float = 0.5
@export var noise_lacunarity: float = 2.0

var terrain_noise: FastNoiseLite
var biome_noise: FastNoiseLite
var resource_noise: FastNoiseLite

var chunks := {}  # Dictionary of Vector2i -> chunk nodes
var generated_chunks := {}  # Dictionary of generated chunk data


func _ready() -> void:
	if world_seed == 0:
		world_seed = randi()
	
	setup_noise_generators()
	print("WorldGenerator initialized with seed: ", world_seed)


func setup_noise_generators() -> void:
	# Terrain height noise
	terrain_noise = FastNoiseLite.new()
	terrain_noise.seed = world_seed
	terrain_noise.frequency = 0.01
	terrain_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	terrain_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	terrain_noise.fractal_octaves = noise_octaves
	terrain_noise.fractal_lacunarity = noise_lacunarity
	terrain_noise.fractal_gain = noise_persistence
	
	# Biome noise (temperature/humidity)
	biome_noise = FastNoiseLite.new()
	biome_noise.seed = world_seed + 1
	biome_noise.frequency = 0.005
	biome_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	
	# Resource distribution noise
	resource_noise = FastNoiseLite.new()
	resource_noise.seed = world_seed + 2
	resource_noise.frequency = 0.02
	resource_noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	resource_noise.cellular_return_type = FastNoiseLite.CELLULAR_RETURN_CELL_VALUE


func generate_world() -> void:
	var total_chunks := world_size_chunks.x * world_size_chunks.y
	var current_chunk := 0
	
	for x in range(world_size_chunks.x):
		for y in range(world_size_chunks.y):
			var chunk_coords := Vector2i(x, y)
			generate_chunk(chunk_coords)
			
			current_chunk += 1
			generation_progress.emit(current_chunk, total_chunks)
			
			# Yield to prevent freezing
			await get_tree().process_frame


func generate_chunk(chunk_coords: Vector2i) -> void:
	if generated_chunks.has(chunk_coords):
		return  # Already generated
	
	var chunk_data := generate_chunk_data(chunk_coords)
	generated_chunks[chunk_coords] = chunk_data
	
	# Create chunk node
	var chunk_node := create_chunk_node(chunk_coords, chunk_data)
	chunks[chunk_coords] = chunk_node
	
	if has_node("../World"):
		$"../World".add_child(chunk_node)
	
	chunk_generated.emit(chunk_coords, chunk_node)


func generate_chunk_data(chunk_coords: Vector2i) -> Dictionary:
	var world_offset := chunk_coords * chunk_size
	var terrain_height_map := []
	var biome_map := []
	var resource_map := []
	var structures := []
	
	# Generate terrain height map
	for x in range(chunk_size + 1):
		var height_row := []
		for y in range(chunk_size + 1):
			var world_x := world_offset.x + x
			var world_y := world_offset.y + y
			
			var height_value := terrain_noise.get_noise_2d(world_x, world_y)
			var height := generation_height + (height_value * 50.0)
			
			height_row.append(height)
		tiernain_height_map.append(height_row)
	
	# Generate biome data
	for x in range(chunk_size):
		for y in range(chunk_size):
			var world_x := world_offset.x + x
			var world_y := world_offset.y + y
			
			var biome_value := biome_noise.get_noise_2d(world_x, world_y)
			var biome_type := get_biome_type(biome_value)
			
			biome_map.append({
				"x": x,
				"y": y,
				"biome": biome_type,
				"temperature": get_temperature(biome_value),
				"humidity": get_humidity(biome_value)
			})
	
	# Generate resource nodes
	generate_resource_nodes(chunk_coords, world_offset, resource_map, structures)
	
	# Generate structures (settlements, ruins, etc.)
	generate_structures(chunk_coords, world_offset, structures)
	
	return {
		"coords": chunk_coords,
		"world_offset": world_offset,
		"height_map": terrain_height_map,
		"biome_map": biome_map,
		"resource_nodes": resource_map,
		"structures": structures,
		"generated_at": Time.get_unix_time_from_system()
	}


func get_biome_type(biome_value: float) -> String:
	# -1.0 to -0.3: Snow
	# -0.3 to 0.0: Temperate
	# 0.0 to 0.3: Forest
	# 0.3 to 1.0: Desert
	
	if biome_value < -0.3:
		return "snow"
	elif biome_value < 0.0:
		return "temperate"
	elif biome_value < 0.3:
		return "forest"
	else:
		return "desert"


func get_temperature(biome_value: float) -> float:
	# Map -1 to 1 to 0 to 40 degrees Celsius
	return (biome_value + 1.0) * 20.0


func get_humidity(biome_value: float) -> float:
	# Map -1 to 1 to 0 to 100%
	return ((biome_value + 1.0) / 2.0) * 100.0


func generate_resource_nodes(chunk_coords: Vector2i, world_offset: Vector2i, resource_map: Array, structures: Array) -> void:
	# Place resource nodes based on noise
	for x in range(0, chunk_size, 10):  # Check every 10 units
		for y in range(0, chunk_size, 10):
			var world_x := world_offset.x + x
			var world_y := world_offset.y + y
			
			var resource_value := resource_noise.get_noise_2d(world_x, world_y)
			
			if resource_value > 0.7:
				var resource_type := get_resource_type(resource_value)
				var amount := randi_range(100, 1000)
				
				resource_map.append({
					"type": resource_type,
					"position": Vector3(x, get_terrain_height(world_x, world_y), y),
					"amount": amount,
					"harvested": 0
				})


func get_resource_type(resource_value: float) -> String:
	var types := ["iron", "copper", "stone", "wood"]
	var index := int((resource_value - 0.7) / 0.3 * types.size())
	return types[clamp(index, 0, types.size() - 1)]


func get_terrain_height(world_x: int, world_y: int) -> float:
	return generation_height + (terrain_noise.get_noise_2d(world_x, world_y) * 50.0)


func generate_structures(chunk_coords: Vector2i, world_offset: Vector2i, structures: Array) -> void:
	# Check if this chunk should have a settlement
	var settlement_chance := 0.05  # 5% chance per chunk
	var noise_value := terrain_noise.get_noise_2d(chunk_coords.x * 0.1, chunk_coords.y * 0.1)
	
	if noise_value > 0.7 and randf() < settlement_chance:
		generate_settlement(chunk_coords, world_offset, structures)
	
	# Check for ruins
	var ruin_chance := 0.1
	if noise_value < -0.5 and randf() < ruin_chance:
		generate_ruins(chunk_coords, world_offset, structures)


func generate_settlement(chunk_coords: Vector2i, world_offset: Vector2i, structures: Array) -> void:
	var settlement_size := randi_range(3, 8)  # 3-8 buildings
	var center_x := chunk_size / 2
	var center_y := chunk_size / 2
	
	var settlement := {
		"type": "settlement",
		"name": generate_settlement_name(),
		"position": Vector3(center_x, get_terrain_height(world_offset.x + center_x, world_offset.y + center_y), center_y),
		"buildings": [],
		"faction": get_random_faction(),
		"population": randi_range(10, 50),
		"wealth": randi_range(100, 1000)
	}
	
	# Generate buildings
	for i in range(settlement_size):
		var angle := (i / float(settlement_size)) * 2 * PI
		var distance := randf_range(20, 50)
		var building_x := center_x + cos(angle) * distance
		var building_y := center_y + sin(angle) * distance
		
		settlement.buildings.append({
			"type": get_random_building_type(),
			"position": Vector3(building_x, get_terrain_height(world_offset.x + building_x, world_offset.y + building_y), building_y),
			"rotation": angle
		})
	
	structures.append(settlement)


func generate_ruins(chunk_coords: Vector2i, world_offset: Vector2i, structures: Array) -> void:
	var ruins := {
		"type": "ruins",
		"position": Vector3(
			randi_range(20, chunk_size - 20),
			0,
			randi_range(20, chunk_size - 20)
		),
		"loot_quality": randi_range(1, 3),
		"danger_level": randi_range(1, 5)
	}
	
	ruins.position.y = get_terrain_height(world_offset.x + ruins.position.x, world_offset.y + ruins.position.z)
	structures.append(ruins)


func generate_settlement_name() -> String:
	var prefixes := ["New", "Old", "North", "South", "East", "West"]
	var suffixes := ["haven", "ford", "bridge", "crossing", "town", "ville"]
	
	return prefixes[randi_range(0, prefixes.size() - 1)] + suffixes[randi_range(0, suffixes.size() - 1)]


func get_random_faction() -> String:
	var factions := ["neutral", "traders", "bandits", "settlers"]
	return factions[randi_range(0, factions.size() - 1)]


func get_random_building_type() -> String:
	var buildings := ["house", "shop", "warehouse", "barracks"]
	return buildings[randi_range(0, buildings.size() - 1)]


func create_chunk_node(chunk_coords: Vector2i, chunk_data: Dictionary) -> Node:
	var chunk_node := Node3D.new()
	chunk_node.name = "Chunk_" + str(chunk_coords.x) + "_" + str(chunk_coords.y)
	chunk_node.add_to_group("chunks")
	
	# Generate mesh from heightmap
	var mesh_instance := create_terrain_mesh(chunk_data.height_map, chunk_coords)
	if mesh_instance:
		chunk_node.add_child(mesh_instance)
	
	# Add resource nodes
	for resource in chunk_data.resource_nodes:
		var resource_node := create_resource_node(resource)
		if resource_node:
			chunk_node.add_child(resource_node)
	
	# Generate structures
	for structure in chunk_data.structures:
		var structure_node := create_structure_node(structure)
		if structure_node:
			chunk_node.add_child(structure_node)
	
	return chunk_node


func create_terrain_mesh(height_map: Array, chunk_coords: Vector2i) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	var mesh := ArrayMesh.new()
	
	# Create terrain mesh from heightmap
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	
	var chunk_size := height_map.size() - 1
	
	# Generate vertices
	for x in range(chunk_size + 1):
		for y in range(chunk_size + 1):
			var height := height_map[x][y]
			vertices.append(Vector3(x, height, y))
			uvs.append(Vector2(x / float(chunk_size), y / float(chunk_size)))
	
	# Generate indices and normals
	for x in range(chunk_size):
		for y in range(chunk_size):
			var top_left := x * (chunk_size + 1) + y
			var top_right := x * (chunk_size + 1) + y + 1
			var bottom_left := (x + 1) * (chunk_size + 1) + y
			var bottom_right := (x + 1) * (chunk_size + 1) + y + 1
			
			# First triangle
			indices.append(top_left)
			indices.append(bottom_left)
			indices.append(top_right)
			
			# Second triangle
			indices.append(top_right)
			indices.append(bottom_left)
			indices.append(bottom_right)
	
	# Create mesh from arrays
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh_instance.mesh = mesh
	
	# Add material
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.4, 0.3, 0.2)
	mesh_instance.set_surface_override_material(0, material)
	
	return mesh_instance


func create_resource_node(resource_data: Dictionary) -> Node3D:
	var resource_node := Node3D.new()
	resource_node.name = "ResourceNode_" + resource_data.type
	
	# Add visual representation
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(1, 2, 1)
	mesh_instance.mesh = mesh
	
	# Set position
	resource_node.global_position = resource_data.position
	
	# Add to groups
	resource_node.add_to_group("resource_nodes")
	resource_node.add_to_group("interactable")
	resource_node.add_to_group("savable_entities")
	
	return resource_node


func create_structure_node(structure_data: Dictionary) -> Node3D:
	var structure_node := Node3D.new()
	structure_node.name = structure_data.name if structure_data.has("name") else "Structure"
	structure_node.global_position = structure_data.position
	
	structure_node.add_to_group("structures")
	structure_node.add_to_group("savable_entities")
	
	return structure_node


func get_chunk_at_world_position(world_pos: Vector3) -> Vector2i:
	var chunk_x := floor(world_pos.x / chunk_size)
	var chunk_y := floor(world_pos.z / chunk_size)
	return Vector2i(chunk_x, chunk_y)


func get_chunk_data(chunk_coords: Vector2i) -> Dictionary:
	return generated_chunks.get(chunk_coords, {})


func get_chunk_node(chunk_coords: Vector2i) -> Node:
	return chunks.get(chunk_coords)


func has_chunk(chunk_coords: Vector2i) -> bool:
	return chunks.has(chunk_coords)


func ensure_chunk_loaded(chunk_coords: Vector2i) -> void:
	if not has_chunk(chunk_coords):
		generate_chunk(chunk_coords)


func unload_chunk(chunk_coords: Vector2i) -> void:
	if chunks.has(chunk_coords):
		var chunk_node = chunks[chunk_coords]
		if is_instance_valid(chunk_node):
			chunk_node.queue_free()
		chunks.erase(chunk_coords)


func get_world_bounds() -> AABB:
	var world_width := world_size_chunks.x * chunk_size
	var world_height := world_size_chunks.y * chunk_size
	
	return AABB(
		Vector3(0, -1000, 0),
		Vector3(world_width, 2000, world_height)
	)


func is_position_in_world_bounds(pos: Vector3) -> bool:
	var bounds := get_world_bounds()
	return bounds.has_point(pos)


func get_terrain_height_at_position(world_pos: Vector3) -> float:
	if not is_position_in_world_bounds(world_pos):
		return 0.0
	
	return get_terrain_height(world_pos.x, world_pos.z)


func save_chunk_state(chunk_coords: Vector2i) -> Dictionary:
	var chunk_data := generated_chunks.get(chunk_coords, {})
	
	return {
		"coords": chunk_coords,
		"world_offset": chunk_data.get("world_offset", Vector2i.ZERO),
		"resource_nodes": chunk_data.get("resource_nodes", []),
		"structures": chunk_data.get("structures", []),
		"modified": true
	}


func load_chunk_state(chunk_state: Dictionary) -> void:
	var chunk_coords := chunk_state.coords
	
	if not generated_chunks.has(chunk_coords):
		generated_chunks[chunk_coords] = {}
	
	generated_chunks[chunk_coords].resource_nodes = chunk_state.get("resource_nodes", [])
	generated_chunks[chunk_coords].structures = chunk_state.get("structures", [])
	
	# Regenerate chunk with loaded data
	if chunks.has(chunk_coords):
		unload_chunk(chunk_coords)
	
	ensure_chunk_loaded(chunk_coords)