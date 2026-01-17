extends Node

# Relations between factions (and player)
# { "FactionA": { "FactionB": 0 } } range -100 to 100
var relations = {}

const NEUTRAL = 0
const FRIENDLY = 50
const ALLIED = 80
const HOSTILE = -50
const WAR = -80

func _ready():
	# Define default factions as per GDD
	var factions = ["OrderOfPhoenix", "WitchCoven", "BanditClans", "TradeGuilds", "Player"]
	for f1 in factions:
		relations[f1] = {}
		for f2 in factions:
			relations[f1][f2] = NEUTRAL

func get_relation(f1: String, f2: String) -> int:
	return relations.get(f1, {}).get(f2, NEUTRAL)

func change_relation(f1: String, f2: String, amount: int):
	if relations.has(f1) and relations[f1].has(f2):
		relations[f1][f2] = clamp(relations[f1][f2] + amount, -100, 100)
		relations[f2][f1] = relations[f1][f2] # Relations are mutual in this simplification
