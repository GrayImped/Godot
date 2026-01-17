extends Node

const SAVE_PATH = "user://savegame.json"

func save_game():
    var save_data = {
        "player_stats": {
            "strength": 10, # Should get actual player stats
            "agility": 10
        },
        "world_seed": WorldGenerator.noise.seed,
        "factions": FactionManager.relations
    }
    
    var file = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
    if file:
        var json_string = JSON.stringify(save_data)
        file.store_string(json_string)
        file.close()

func load_game():
    if not FileAccess.file_exists(SAVE_PATH):
        return
    
    var file = FileAccess.open(SAVE_PATH, FileAccess.READ)
    if file:
        var json_string = file.get_as_text()
        var save_data = JSON.parse_string(json_string)
        if save_data:
            # Apply save_data to managers
            WorldGenerator.noise.seed = save_data.world_seed
            FactionManager.relations = save_data.factions
        file.close()
