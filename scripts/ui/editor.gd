class_name EditorUI
extends CanvasLayer

signal editor_saved()
signal editor_closed()

var current_file_path: String = ""
var is_modified: bool = false

func _ready() -> void:
	# Initialize editor UI
	setup_editor_menus()
	setup_editor_panels()
	print("Editor UI initialized")

func setup_editor_menus() -> void:
	# Connect menu items
	if has_node("UIContainer/MenuBar/FileMenu"):
		var file_menu = $UIContainer/MenuBar/FileMenu.get_popup()
		file_menu.add_item("New", 0)
		file_menu.add_item("Open", 1)
		file_menu.add_item("Save", 2)
		file_menu.add_item("Save As", 3)
		file_menu.add_separator()
		file_menu.add_item("Exit Editor", 4)
		file_menu.id_pressed.connect(_on_file_menu_selected)

func setup_editor_panels() -> void:
	# Setup tree view
	if has_node("UIContainer/EditorPanel/TreePanel/Tree"):
		var tree = $UIContainer/EditorPanel/TreePanel/Tree
		tree.hide_root = true
		create_tree_items(tree)

func create_tree_items(tree: Tree) -> void:
	var root = tree.create_item()
	root.set_text(0, "Game Data")
	
	# Add data categories
	var items_cat = tree.create_item(root)
	items_cat.set_text(0, "Items")
	
	var recipes_cat = tree.create_item(root)
	recipes_cat.set_text(0, "Recipes")
	
	var factions_cat = tree.create_item(root)
	factions_cat.set_text(0, "Factions")
	
	var npcs_cat = tree.create_item(root)
	npcs_cat.set_text(0, "NPCs")

func _on_file_menu_selected(id: int) -> void:
	match id:
		0:  # New
			new_file()
		1:  # Open
			open_file_dialog()
		2:  # Save
			save_current_file()
		3:  # Save As
			save_file_as_dialog()
		4:  # Exit Editor
			close_editor()

func new_file() -> void:
	current_file_path = ""
	is_modified = false
	if has_node("UIContainer/EditorPanel/InspectorPanel/Inspector"):
		clear_inspector()

func open_file_dialog() -> void:
	# Implementation for opening files
	print("Open file dialog")

func save_current_file() -> void:
	if current_file_path.is_empty():
		save_file_as_dialog()
	else:
		perform_save(current_file_path)

func save_file_as_dialog() -> void:
	print("Save file as dialog")

func perform_save(file_path: String) -> void:
	print("Saving to: " + file_path)
	editor_saved.emit()
	is_modified = false

func close_editor() -> void:
	if is_modified:
		# Ask to save changes
		print("Save changes before closing?")
	
	editor_closed.emit()
	get_tree().root.remove_child(self)

func clear_inspector() -> void:
	# Clear all inspector fields
	var inspector = $UIContainer/EditorPanel/InspectorPanel/Inspector
	for child in inspector.get_children():
		child.queue_free()

func _on_inspector_property_changed(property_name: String, new_value: Variant) -> void:
	is_modified = true

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		close_editor()