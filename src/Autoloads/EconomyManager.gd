extends Node

# Dictionary of item prices per city
# { "CityName": { "ItemName": price } }
var prices = {}

func _ready():
	# Initialize some cities and prices
	pass

func get_price(city: String, item_name: String) -> int:
	if prices.has(city) and prices[city].has(item_name):
		return prices[city][item_name]
	return 10 # Default price

func update_price(city: String, item_name: String, supply: int, demand: int):
	# Simplified supply/demand price logic
	var base_price = 10
	var new_price = base_price * (float(demand) / float(supply + 1))
	if not prices.has(city):
		prices[city] = {}
	prices[city][item_name] = int(new_price)
