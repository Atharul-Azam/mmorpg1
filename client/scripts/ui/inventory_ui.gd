extends CanvasLayer
## Inventory and equipment window. Asks Character to change things.

signal toggled(is_open: bool)
signal drop_confirmed(index: int)
signal message(text: String)

const UiStyle := preload("res://scripts/ui/ui_style.gd")
const Character := preload("res://scripts/stats/character.gd")
const Equipment := preload("res://scripts/items/equipment.gd")
const PlayerInput := preload("res://scripts/player/player_input.gd")

const SLOT_SIZE := Vector2(24, 24)
const COLUMNS := 5

var _character: Character
var _window: PanelContainer
var _slots: Array[Button] = []
var _worn: Dictionary = {}
var _name: Label
var _details: Label
var _primary: Button
var _drop: Button
var _confirm: HBoxContainer
var _question: Label
## Selected inventory slot, or -1. At most one of the two selections is set.
var _selected := -1
var _selected_worn := ""


func setup(character: Character) -> void:
	_character = character
	_build()
	character.inventory.changed.connect(_on_contents_changed)
	character.equipment.changed.connect(_on_contents_changed)
	character.stats.changed.connect(refresh)
	_window.hide()
	refresh()


func is_open() -> bool:
	return _window.visible


func set_open(open: bool) -> void:
	if open == is_open():
		return
	_window.visible = open
	_confirm.hide()
	refresh()
	toggled.emit(open)


func _unhandled_input(event: InputEvent) -> void:
	if PlayerInput.is_typing(get_viewport()):
		return
	if event.is_action_pressed("toggle_inventory"):
		set_open(not is_open())
		get_viewport().set_input_as_handled()
	elif is_open() and event.is_action_pressed("ui_cancel"):
		set_open(false)
		get_viewport().set_input_as_handled()


func refresh() -> void:
	for i in _slots.size():
		var stack := _character.inventory.stack_at(i)
		_show_item(_slots[i], stack.get("id", ""), stack.get("count", 0), i == _selected)
	for slot: String in _worn:
		_show_item(_worn[slot], _character.equipment.item_in(slot), 1, slot == _selected_worn)
	_refresh_details()


func _on_contents_changed() -> void:
	# Never leave a drop question pointing at contents that have changed.
	_confirm.hide()
	refresh()


func _show_item(button: Button, id: String, count: int, selected: bool) -> void:
	button.icon = null
	if id != "":
		button.icon = load(_character.items.get_item(id)["icon"])
	var amount: Label = button.get_child(0)
	amount.text = str(count) if count > 1 else ""
	button.modulate = Color(1.35, 1.25, 0.8) if selected else Color.WHITE


func _selected_id() -> String:
	if _selected_worn != "":
		return _character.equipment.item_in(_selected_worn)
	return _character.inventory.stack_at(_selected).get("id", "")


func _refresh_details() -> void:
	var id := _selected_id()
	var alive := not _character.stats.is_dead()
	_primary.visible = false
	_drop.visible = false
	if id == "":
		_name.text = "Nothing selected"
		_details.text = "Click an item to see it."
		return
	var item := _character.items.get_item(id)
	_name.text = item["name"]
	var text: String = item["description"]
	if item["attack_bonus"] > 0:
		text += "\nAttack +%d" % item["attack_bonus"]
	if item["defense_bonus"] > 0:
		text += "\nDefense +%d" % item["defense_bonus"]
	_details.text = text
	_primary.disabled = not alive
	_drop.disabled = not alive
	if _selected_worn != "":
		_primary.text = "Unequip"
		_primary.visible = true
		return
	_drop.visible = true
	if item["category"] in Equipment.SLOTS:
		_primary.text = "Equip"
		_primary.visible = true
	elif item["category"] == "consumable":
		_primary.text = "Use"
		_primary.visible = true


func _select_slot(index: int) -> void:
	_selected = index
	_selected_worn = ""
	_confirm.hide()
	refresh()


func _select_worn(slot: String) -> void:
	_selected = -1
	_selected_worn = slot
	_confirm.hide()
	refresh()


func _on_primary_pressed() -> void:
	if _selected_worn != "":
		if not _character.unequip(_selected_worn):
			message.emit("No room in your inventory")
	elif _primary.text == "Equip":
		_character.equip(_selected)
	elif not _character.use(_selected):
		message.emit("You are already at full health")
	refresh()


func _on_drop_pressed() -> void:
	var stack := _character.inventory.stack_at(_selected)
	if stack.is_empty():
		return
	_question.text = "Drop %d?" % stack["count"]
	_confirm.show()


func _on_drop_confirmed() -> void:
	_confirm.hide()
	drop_confirmed.emit(_selected)


func _build() -> void:
	var root := Control.new()
	root.theme = UiStyle.theme()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	_window = PanelContainer.new()
	_window.position = Vector2(188, 28)
	_window.custom_minimum_size = Vector2(284, 160)
	root.add_child(_window)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 8)
	_window.add_child(columns)

	var left := VBoxContainer.new()
	columns.add_child(left)
	left.add_child(UiStyle.label("Inventory (I)", UiStyle.GOLD))
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	left.add_child(grid)
	for i in _character.inventory.SLOT_COUNT:
		var button := _slot_button()
		button.pressed.connect(_select_slot.bind(i))
		grid.add_child(button)
		_slots.append(button)
	left.add_child(UiStyle.label("Weapon / Helmet / Chest", UiStyle.GOLD))
	var worn_row := HBoxContainer.new()
	left.add_child(worn_row)
	for slot in Equipment.SLOTS:
		var button := _slot_button()
		button.tooltip_text = slot.capitalize()
		button.pressed.connect(_select_worn.bind(slot))
		worn_row.add_child(button)
		_worn[slot] = button

	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(124, 0)
	columns.add_child(right)
	_name = UiStyle.label("", UiStyle.GOLD)
	right.add_child(_name)
	_details = UiStyle.label()
	_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_details.custom_minimum_size = Vector2(124, 60)
	right.add_child(_details)
	_primary = UiStyle.button()
	_primary.pressed.connect(_on_primary_pressed)
	right.add_child(_primary)
	_drop = UiStyle.button("Drop")
	_drop.pressed.connect(_on_drop_pressed)
	right.add_child(_drop)
	_confirm = HBoxContainer.new()
	right.add_child(_confirm)
	_question = UiStyle.label()
	_confirm.add_child(_question)
	var yes := UiStyle.button("Yes")
	yes.pressed.connect(_on_drop_confirmed)
	_confirm.add_child(yes)
	var no := UiStyle.button("No")
	no.pressed.connect(_confirm.hide)
	_confirm.add_child(no)
	_confirm.hide()


func _slot_button() -> Button:
	var button := UiStyle.button()
	button.custom_minimum_size = SLOT_SIZE
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var amount := UiStyle.label()
	amount.set_anchors_preset(Control.PRESET_FULL_RECT)
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	amount.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	amount.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(amount)
	return button
