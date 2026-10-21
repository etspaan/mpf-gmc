# Copyright 2021 Paradigm Tilt

extends HBoxContainer
class_name SettingsItem

@export var title: String
@export var variable: String
## The setting's name, which MPF's service mode saves by.
@export var setting_name: String
@export var options: Dictionary
@export var loop: bool = false
@export var selected_value = 0
@export var default: int

var callback
var is_focused := false
var is_option_focused := false
var _value_before_edit

# TODO: Find a better way to make programattic for different service arrangements
const IS_TOGGLE_STYLE: bool = false

func populate(setting=null):
	# Accept a setting object from Game.settings as init values
	if not setting:
		push_error("No setting provided when instantiating Settings_Item.")
		return
	self.variable = setting.variable
	self.setting_name = setting.get("name", setting.variable)
	self.title = setting.label
	self.default = setting.default
	if setting.get("options"):
		self.options = setting["options"]
	# Look for a custom value in machine vars
	if MPF.game.machine_vars.has(setting.variable):
		self.selected_value = MPF.game.machine_vars[setting.variable]
	else:
		self.selected_value = self.default

func _ready() -> void:
	self.focus_entered.connect(self._focus_entered)
	self.focus_exited.connect(self._focus_exited)
	self.ready()

# Native methods like _ready() cannot be overridden in subclasses.
# Use a new public method instead
func ready():
	$Setting.text = " %s" % title
	if callback:
		$Option.visible = false
	else:
		# Parser will convert boolean keys to strings, revert back
		if typeof(selected_value) == TYPE_BOOL:
			if selected_value == true:
				selected_value = 1
			elif selected_value == false:
				selected_value = 0
		# Haggis Fathom patch: a boolean machine var can also arrive as the string
		# "True"/"False", and a whole-number value as 2.0 against int keys (or 2
		# against float keys); match it to the option key's type.
		if typeof(selected_value) == TYPE_STRING and selected_value in ["True", "False"]:
			selected_value = 1 if selected_value == "True" else 0
		if not selected_value in options and typeof(selected_value) in [TYPE_INT, TYPE_FLOAT]:
			for k in options:
				if typeof(k) in [TYPE_INT, TYPE_FLOAT] and is_equal_approx(float(k), float(selected_value)):
					selected_value = k
					break
		# Parser will convert "None" to null. Re-vert back
		assert(selected_value in options, "Setting %s has no option for selected value %s. Available options: %s" % [title, selected_value, options])
		if options[selected_value] == null:
			options[selected_value] = "None"
		set_option_text_and_color()

func _focus_entered() -> void:
	self.is_focused = true
	$Setting.button_pressed = true

func _focus_exited() -> void:
	# Leaving mid-edit (Start back to the tabs) drops the edit.
	if is_option_focused:
		self.cancel_edit()
	self.is_focused = false
	$Setting.button_pressed = false

func _input(event: InputEvent) -> void:
	if not event.is_class("InputEventKey") or event.key_label != -1:
		return
	if not self.is_focused:
		return

	# Haggis Fathom patch: Enter selects the option, +/- (up/down) change it,
	# Enter again keeps the new value and Esc puts the old one back.
	if not is_option_focused:
		if event.keycode == KEY_ENTER:
			get_window().set_input_as_handled()
			if callback:
				callback.call_func()
			else:
				is_option_focused = true
				_value_before_edit = selected_value
				self.set_setting_background_color(true)
		return
	match event.keycode:
		KEY_UP:
			select_option(1)
		KEY_DOWN:
			select_option(-1)
		KEY_ENTER:
			self.end_edit()
			self.save()
		KEY_ESCAPE:
			self.cancel_edit()
		_:
			return
	get_window().set_input_as_handled()

func end_edit() -> void:
	is_option_focused = false
	self.set_setting_background_color(false)

func cancel_edit() -> void:
	self.end_edit()
	if selected_value != _value_before_edit:
		selected_value = _value_before_edit
		self.show_value()
		self.cancelled()

# Called after Esc restores the value from before the edit.
func cancelled() -> void:
	pass

func show_value() -> void:
	set_option_text_and_color()

func save() -> void:
	# Haggis Fathom patch: MPF's service mode looks the setting up by name
	# (`variable` is the setting's name there), not by its machine variable;
	# every Haggis setting has its own machine_var, so none of them saved.
	MPF.server.send_event("service_trigger&action=setting&variable=%s&value=%s" % [setting_name, selected_value])

func select_option(direction: int = 0) -> void:
	var keys = options.keys()
	var next: int = (keys.find(selected_value) + direction) if direction else 0

	# Allow some options to loop back around on left/right
	if loop:
		# Default Godot modulo allows negatives, so use posmod instead
		next = posmod(next, keys.size())
	if next >= 0 and next < keys.size():
		selected_value = keys[next]
		set_option_text_and_color()

func set_option_text_and_color() -> void:
	if selected_value == default:
		$Option.text = options[selected_value] + " (default)"
		$Option.set("theme_override_colors/font_color", Color(1,1,1,1))
	else:
		$Option.text = options[selected_value]
		$Option.set("theme_override_colors/font_color", Color(0.98,0.34,0,1))

func set_setting_background_color(is_invoked: bool) -> void:
	if not is_invoked:
		$Setting.remove_theme_stylebox_override("pressed")
		return
	# Steal the "hover" stylebox, for convenience
	$Setting.add_theme_stylebox_override("pressed", $Setting.get_theme_stylebox("hover"))

func _to_string() -> String:
	return "<SettingsItem:%s>" % variable
