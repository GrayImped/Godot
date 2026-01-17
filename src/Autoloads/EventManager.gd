extends Node

signal character_died(character: Character)
signal faction_relation_changed(f1: String, f2: String, new_relation: int)
signal item_crafted(item: Item, character: Character)
signal research_completed(tech: Technology)

func emit_character_died(character: Character):
	character_died.emit(character)

func emit_faction_relation_changed(f1: String, f2: String, new_relation: int):
	faction_relation_changed.emit(f1, f2, new_relation)
