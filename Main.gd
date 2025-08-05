extends Control

# ===== SIGNALS BUG REPRODUCTION =====
# Bug is at line 134-135 in GameLogic.execute_expression_with_animation()
# Line 134 (commented): _emit_highlight_signal(line_index, [])  # THE FIX
# Line 135 (active): expression_highlighted.emit(line_index, [])  # THE BUG

# ===== SIMPLE EXPRESSION CLASSES =====

class SimpleLogicalExpression:
	extends RefCounted
	
	func evaluate(context: Dictionary) -> Variant:
		return 0
	
	func get_display_text() -> String:
		return "expression"

class SimpleAssignment:
	extends SimpleLogicalExpression
	
	var variable: String
	var operation: String  
	var value: SimpleLogicalExpression
	
	func _init(var_name: String, op: String, val: SimpleLogicalExpression):
		variable = var_name
		operation = op
		value = val
	
	func get_display_text() -> String:
		return variable + " " + operation + " " + value.get_display_text()

class SimpleVariable:
	extends SimpleLogicalExpression
	
	var name: String
	
	func _init(var_name: String):
		name = var_name
	
	func get_display_text() -> String:
		return name

class SimpleConstant:
	extends SimpleLogicalExpression
	
	var value: int
	
	func _init(val: int):
		value = val
	
	func get_display_text() -> String:
		return str(value)

class SimpleAdd:
	extends SimpleLogicalExpression
	
	var left: SimpleLogicalExpression
	var right: SimpleLogicalExpression
	
	func _init(l: SimpleLogicalExpression, r: SimpleLogicalExpression):
		left = l
		right = r
	
	func get_display_text() -> String:
		return left.get_display_text() + " + " + right.get_display_text()

class SimpleStaticList:
	extends SimpleLogicalExpression
	
	var items: Array
	
	func _init(item_array: Array):
		items = item_array
	
	func get_iterator(context: Dictionary) -> Array:
		return items
	
	func get_display_text() -> String:
		return str(items)

class SimpleForLoop:
	extends SimpleLogicalExpression
	
	var iterator: String
	var iterable_expression: SimpleLogicalExpression
	var body: Array[SimpleLogicalExpression]
	
	func _init(iter: String, iterable: SimpleLogicalExpression, body_exprs: Array):
		iterator = iter
		iterable_expression = iterable
		body = []
		for expr in body_exprs:
			body.append(expr)
	
	func get_display_text() -> String:
		var body_text = ""
		for expr in body:
			body_text += expr.get_display_text() + "; "
		return "for " + iterator + " in " + iterable_expression.get_display_text() + ": " + body_text

# ===== GAME LOGIC WITH SIGNALS BUG =====

class GameLogic:
	extends RefCounted
	
	signal expression_highlighted(line_index: int, highlight_path: Array[int])
	
	var current_loop: Array[SimpleLogicalExpression] = []
	var scene_tree: SceneTree
	
	func initialize():
		setup_initial_loop()
	
	func setup_initial_loop():
		# Simple loop: score = 0, for i in [0,1,2,3]: score = score + 1
		var score_init = SimpleAssignment.new("score", "=", SimpleConstant.new(0))
		
		var score_var = SimpleVariable.new("score")
		var one_constant = SimpleConstant.new(1)
		var score_plus_one = SimpleAdd.new(score_var, one_constant)
		var score_increment = SimpleAssignment.new("score", "=", score_plus_one)
		
		var static_iter = SimpleStaticList.new([0, 1, 2, 3])
		var for_loop = SimpleForLoop.new("i", static_iter, [score_increment])
		
		current_loop = [score_init, for_loop]
	
	func get_current_loop() -> Array[SimpleLogicalExpression]:
		return current_loop
	
	func set_scene_tree(tree: SceneTree):
		scene_tree = tree
	
	func get_tree():
		return scene_tree
	
	func execute_loop():
		for i in range(current_loop.size()):
			var expr = current_loop[i]
			await execute_expression_with_animation(expr, i)
	
	# For some reason this allows expressions outside of loops to highlight, so I'm keeping it
	func _emit_highlight_signal(line: int, path: Array[int]):
		expression_highlighted.emit(line, path)
	
	func execute_expression_with_animation(expr: SimpleLogicalExpression, line_index: int):
		await get_tree().create_timer(0.8).timeout
		
		if expr is SimpleForLoop:
			await execute_loop_recursive(expr as SimpleForLoop, line_index, [])
		else:
			print("DEBUG: emitting expression_highlighted line: " + str(line_index) + ", path: []")
			# BUG REPRODUCTION: These are the critical lines
			#_emit_highlight_signal(line_index, [])  # Line 134: THE FIX
			expression_highlighted.emit(line_index, [])  # Line 135: THE BUG
	
	func execute_loop_recursive(loop: SimpleForLoop, line_index: int, current_path: Array[int]):
		var items = loop.iterable_expression.get_iterator({}) if loop.iterable_expression else []
		
		for item in items:
			# Highlight loop declaration
			var declaration_path = current_path.duplicate()
			declaration_path.append(-2)
			print("DEBUG: emitting expression_highlighted line: " + str(line_index) + ", path: " + str(declaration_path))
			expression_highlighted.emit(line_index, declaration_path)
			await get_tree().create_timer(0.5).timeout
			
			# Execute each body expression in the loop
			for body_index in range(loop.body.size()):
				var body_expr = loop.body[body_index]
				
				# Create path for this body expression
				var body_path = current_path.duplicate()
				body_path.append(body_index)
				
				# Highlight the current body expression
				print("DEBUG: emitting expression_highlighted line: " + str(line_index) + ", path: " + str(body_path))
				expression_highlighted.emit(line_index, body_path)
				await get_tree().create_timer(0.5).timeout

# ===== MAIN UI =====

# UI Elements
@onready var code_label: RichTextLabel = $VBoxContainer/CodeArea/CodeScrollContainer/CodeLabel
@onready var execute_button: Button = $VBoxContainer/ExecuteButton

# Component instances
var game_logic: GameLogic

# Expression rendering helper
var current_highlight_line: int = -1
var current_highlight_path: Array[int] = []

func _ready():
	# Initialize game logic
	game_logic = GameLogic.new()
	game_logic.set_scene_tree(get_tree())
	game_logic.initialize()
	
	# Connect signals
	game_logic.expression_highlighted.connect(_on_expression_highlighted)
	
	# Connect button
	execute_button.pressed.connect(_on_execute_pressed)
	
	# Display initial code
	update_code_display()

func _on_execute_pressed():
	game_logic.execute_loop()

func _on_expression_highlighted(line_index: int, highlight_path: Array[int]):
	print("Signal received: line=", line_index, " path=", highlight_path)
	current_highlight_line = line_index
	current_highlight_path = highlight_path
	update_code_display()

func update_code_display():
	var current_loop = game_logic.get_current_loop()
	var code_text = ""
	
	for i in range(current_loop.size()):
		var expr = current_loop[i]
		var line_text = get_expression_display_text(expr)
		
		# Highlight current line if this is it
		if i == current_highlight_line:
			line_text = "[bgcolor=yellow][color=black]" + line_text + "[/color][/bgcolor]"
		
		code_text += line_text + "\n"
	
	code_label.text = code_text

func get_expression_display_text(expr) -> String:
	if expr.has_method("get_display_text"):
		return expr.get_display_text()
	else:
		return str(expr)
