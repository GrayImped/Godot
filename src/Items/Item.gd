extends Resource
class_name Item

@export var item_name: String = ""
@export var weight: float = 1.0
@export var value: int = 0
@export var icon: Texture2D

enum Category { RAW, PROCESSED, CONSUMABLE, EQUIPMENT, TOOL }
@export var category: Category = Category.RAW
