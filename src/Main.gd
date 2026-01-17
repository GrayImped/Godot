extends Node2D

@onready var player = $Player

func _ready():
	print("Welcome to Medieval Dominion!")
	# Initial world setup
	if not GameManager.load_game():
		_setup_new_game()

func _setup_new_game():
	print("Setting up new game...")
	# New game initialization logic
