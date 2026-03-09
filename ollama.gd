extends Control


const GENERATE_URL := "http://127.0.0.1:11434/api/generate"

const system := """
You are an interactive machine simulating the workings of a neurodivergent brain. Given a strucutred json list of messages, output a single word for each message. Make sure to come up with a different word, but related to the input word. Similarity measured either by semantic distance or synonym/antonym. The messages may be phrases or single words. Your output must also be in a structure JSON list. 
"""

@onready var conversation_display: RichTextLabel = %ConversationDisplay
@onready var prompt_input: LineEdit = %PromptInput
@onready var send_button: Button = %SendButton
@onready var status_label: Label = %StatusLabel
@onready var clear_button: Button = %ClearButton

var model := "gemma3:1b"
var _http_request: HTTPRequest
var _messages: Array = []
var _start_time: int = 0
var _is_waiting: bool = false

func _ready() -> void:
	_http_request = HTTPRequest.new()
	add_child(_http_request)
	_http_request.request_completed.connect(_on_request_completed)
	# Setup input
	send_button.pressed.connect(_on_send_pressed)
	prompt_input.text_submitted.connect(_on_prompt_submitted)
	clear_button.pressed.connect(_on_clear_pressed)
	
	prompt_input.grab_focus()
	
	_update_status("Ready")
	_append_system("Welcome! Select a model and send a message.")


func _on_send_pressed() -> void:
	_send_current_prompt()
	prompt_input.grab_click_focus()


func _on_prompt_submitted(_text: String) -> void:
	_send_current_prompt()


func _on_clear_pressed() -> void:
	_messages.clear()
	conversation_display.clear()
	thought_arr = []
	_clear_generated_boxes()
	_append_system("Conversation cleared.")
	_update_status("Ready")


func _send_current_prompt() -> void:
	var prompt := prompt_input.text.strip_edges()
	if prompt.is_empty() or _is_waiting:
		return
	
	prompt_input.text = ""
	_append_user(prompt)
	_messages.append({"role": "user", "content": prompt})
	_start_time = Time.get_ticks_msec()
	_send_request()

func _send_request() -> void:
	_is_waiting = true
	_update_status("Waiting for response...")
	send_button.disabled = true
	
	var body: Dictionary
	var url: String
	
	url = GENERATE_URL
	body = {
		"model": "gemma3:1b",
		"prompt": _messages[-1].content,
		"system": system,
		"format": {
			"type": "object",
			"properties": {
			"responses": {
				"type": "array",
				"items": {"type": "string"}
				}
			}
		},
		"stream": false
	}
	
	var error := _http_request.request(url, ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify(body))
	if error != OK:
		_append_error("Failed to send request: %s" % error_string(error))
		_finish_request()
		
func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS:
		if result == HTTPRequest.RESULT_TIMEOUT:
			_append_error("Request timed out - is Ollama running?")
		else:
			_append_error("HTTP request failed: %s" % result)
		_finish_request()
		return
	
	if response_code != 200:
		_append_error("HTTP %s: %s" % [response_code, body.get_string_from_utf8()])
		_finish_request()
		return
	
	var json := JSON.new()
	if json.parse(body.get_string_from_utf8()) != OK:
		_append_error("JSON parse error: %s" % json.get_error_message())
		_finish_request()
		return
	
	var response: Dictionary = json.data
	
	_handle_generate_response(response)


func _finish_request(response: Dictionary = {}) -> void:
	_is_waiting = false
	send_button.disabled = false
	
	var elapsed := (Time.get_ticks_msec() - _start_time) / 1000.0
	var status := "Done in %.2fs" % elapsed
	
	if response.has("total_duration"):
		var model_time: float = response.total_duration / 1_000_000_000.0
		status += " (model: %.2fs)" % model_time
	
	_update_status(status)

func _handle_generate_response(response: Dictionary) -> void:
	var text: String = response.get("response", "")
	create_text_boxes_from_json(text)
	_finish_request(response)


func _update_status(text: String) -> void:
	status_label.text = text
func _append_error(text: String) -> void:
	conversation_display.append_text("[color=red][b]Error:[/b] %s[/color]\n\n" % text)


func _append_system(text: String) -> void:
	conversation_display.append_text("[color=gray][i]%s[/i][/color]\n\n" % text)

func _append_user(text: String) -> void:
	conversation_display.append_text("[color=lime][b]You:[/b][/color] %s\n\n" % text)


func _append_assistant(text: String) -> void:
	conversation_display.append_text("[color=white][b]Assistant:[/b][/color] %s\n\n" % text)

# Padding inside each panel
@export var pad_left: int = 10
@export var pad_top: int = 6
@export var pad_right: int = 10
@export var pad_bottom: int = 6

# Size limits
@export var box_min_width: int = 80
@export var box_min_height: int = 30
@export var box_max_width: int = 300
@export var box_max_height: int = 140

@export var label_max_lines: int = 3

var thought_arr := []

# Public function
func create_text_boxes_from_json(json_or_dict):
	var arr: Array = []
	var parsed = JSON.parse_string(json_or_dict)
	if parsed == null:
		push_error("Invalid JSON.")
		return
	arr = parsed["responses"]

	#elif json_or_dict is Dictionary or json_or_dict is Array:
		#arr = _extract_string_array(json_or_dict)
#
	#else:
		#push_error("Unsupported input type.")
		#return

	if arr.is_empty():
		return
	
	thought_arr += arr
	_clear_generated_boxes()
	

	for text in thought_arr:
		_spawn_text_box(str(text))
	


func _extract_string_array(data) -> Array:
	if data is Array:
		return data
	

	return []


func _clear_generated_boxes():
	for child in get_children():
		if child.is_in_group("generated_text_boxes"):
			child.queue_free()


func _spawn_text_box(text: String):
	var panel := Panel.new()
	panel.add_to_group("generated_text_boxes")

	# Optional: light background color override
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.95, 0.95, 0.95, 1.0)
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	style.corner_radius_bottom_right = 8
	panel.add_theme_stylebox_override("panel", style)

	var label := Label.new()
	var font_color = Color()
	var label_settings = LabelSettings.new()
	label_settings.font_color = font_color
	label.label_settings = label_settings
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true



	panel.add_child(label)

	# Make label fill panel with padding
	label.anchor_left = 0
	label.anchor_top = 0
	label.anchor_right = 1
	label.anchor_bottom = 1

	label.offset_left = pad_left
	label.offset_top = pad_top
	label.offset_right = -pad_right
	label.offset_bottom = -pad_bottom

	# Rough size estimation (simple heuristic)
	var guess_w = clamp(text.length() * 8 + pad_left + pad_right, box_min_width, box_max_width)
	var guess_h = clamp(label_max_lines * 22 + pad_top + pad_bottom, box_min_height, box_max_height)

	panel.custom_minimum_size = Vector2(guess_w, guess_h)

	add_child(panel)

	# Use top-left positioning
	panel.anchor_left = 0
	panel.anchor_top = 0
	panel.anchor_right = 0
	panel.anchor_bottom = 0

	# Ensure layout updates before positioning
	await get_tree().process_frame

	var parent_size: Vector2 = size
	var box_size: Vector2 = panel.size

	var max_x = max(0.0, parent_size.x - box_size.x)
	var max_y = max(0.0, parent_size.y - box_size.y)

	var rx = randf() * max_x
	var ry = randf() * max_y

	panel.position = Vector2(rx, ry)
