extends Node

var noise: FastNoiseLite

func _ready():
	noise = FastNoiseLite.new()
	noise.seed = randi()
	noise.frequency = 0.01
	noise.noise_type = FastNoiseLite.TYPE_PERLIN

func generate_chunk(chunk_pos: Vector2i):
	# Placeholder for chunk generation logic
	pass

func get_height_at(pos: Vector2) -> float:
	return noise.get_noise_2d(pos.x, pos.y)
