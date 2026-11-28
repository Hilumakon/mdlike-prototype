extends Node2D
## Emberdeep Delve — a tiny original fantasy medieval Mystery Dungeon-like.
## Tile-based, turn-based, procedural floors, hero + one companion.
## Placeholder visuals only: coloured tiles and letter characters.

const TILE = 32
const GRID_W = 48
const GRID_H = 32
const WALL = 0
const FLOOR = 1
const DIRS = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

enum State { TITLE, PLAYING, CAMP, GAME_OVER }

var rng := RandomNumberGenerator.new()
var state: State = State.TITLE
var grid: Array = []
var rooms: Array[Rect2i] = []
var stairs_pos := Vector2i.ZERO
var floor_num := 1
var hero: Entity = null
var companion: Entity = null
var enemies: Array[Entity] = []
var message := ""

var canvas: CanvasLayer
var camera: Camera2D
var hud: Control
var hud_floor: Label
var hud_hero_hp: Label
var hud_ally_hp: Label
var hud_msg: Label
var dpad: Control
var screen_title: Control
var screen_camp: Control
var screen_over: Control
var camp_body: Label
var camp_button: Button
var over_body: Label


func _ready() -> void:
	rng.randomize()
	camera = Camera2D.new()
	camera.position = Vector2(GRID_W * TILE / 2, GRID_H * TILE / 2)
	add_child(camera)
	camera.make_current()
	build_ui()
	show_only(screen_title)


# ---------------------------------------------------------------- game flow

func start_game() -> void:
	floor_num = 1
	hero = Entity.new()
	hero.name = "Aldric"
	hero.kind = "hero"
	hero.ch = "@"
	hero.color = Color(1.0, 0.85, 0.3)
	hero.max_hp = 20
	hero.hp = 20
	hero.atk = 5
	hero.alive = true
	companion = Entity.new()
	companion.name = "Mira"
	companion.kind = "ally"
	companion.ch = "&"
	companion.color = Color(0.4, 0.9, 0.5)
	companion.max_hp = 16
	companion.hp = 16
	companion.atk = 3
	companion.alive = true
	generate_floor()
	set_message("You enter Emberdeep. Find the stairs (>) and descend.")
	state = State.PLAYING
	show_only(null)
	update_hud()
	update_camera()
	queue_redraw()


func descend() -> void:
	floor_num += 1
	hero.hp = mini(hero.max_hp, hero.hp + 6)
	if companion.alive:
		companion.hp = mini(companion.max_hp, companion.hp + 6)
	else:
		companion.alive = true
		companion.hp = companion.max_hp / 2
	generate_floor()
	set_message("You descend to floor %d. The dark deepens." % floor_num)
	state = State.PLAYING
	show_only(null)
	update_hud()
	update_camera()
	queue_redraw()


func game_over() -> void:
	state = State.GAME_OVER
	over_body.text = "The deep claims another delver.\n\nYou reached floor %d." % floor_num
	show_only(screen_over)
	update_hud()
	queue_redraw()


func open_camp() -> void:
	state = State.CAMP
	var ally_line := ""
	if companion.alive:
		ally_line = "Mira: %d/%d HP" % [companion.hp, companion.max_hp]
	else:
		ally_line = "Mira: fallen — she will recover below."
	camp_body.text = "Floor %d cleared!\n\nAldric: %d/%d HP\n%s\n\nRest a moment, then descend." % [floor_num, hero.hp, hero.max_hp, ally_line]
	camp_button.text = "Descend to Floor %d" % (floor_num + 1)
	show_only(screen_camp)
	update_hud()
	queue_redraw()


func state_name() -> String:
	match state:
		State.TITLE:
			return "TITLE"
		State.PLAYING:
			return "PLAYING"
		State.CAMP:
			return "CAMP"
		State.GAME_OVER:
			return "GAME_OVER"
	return "?"


# ---------------------------------------------------------------- turns

func hero_move(d: Vector2i) -> void:
	if state != State.PLAYING:
		return
	var target := hero.pos + d
	if not grid_in_bounds(target) or grid[target.y][target.x] == WALL:
		set_message("You bump into the wall.")
		end_turn()
		return
	var occ := entity_at(target)
	if occ != null:
		if occ.kind == "rat" or occ.kind == "guard":
			attack(hero, occ)
		else:
			set_message("Mira is in the way.")
			end_turn()
			return
	else:
		hero.pos = target
		if target == stairs_pos:
			open_camp()
			return
	end_turn()


func wait_turn() -> void:
	if state != State.PLAYING:
		return
	set_message("You wait and catch your breath.")
	end_turn()


func end_turn() -> void:
	if state != State.PLAYING:
		return
	companion_turn()
	if state != State.PLAYING:
		return
	enemies_turn()
	update_hud()
	update_camera()
	queue_redraw()
	if hero.hp <= 0:
		game_over()


func companion_turn() -> void:
	if companion == null or not companion.alive:
		return
	var target: Entity = null
	for d in DIRS:
		var occ := entity_at(companion.pos + d)
		if occ != null and (occ.kind == "rat" or occ.kind == "guard"):
			if target == null or occ.hp < target.hp:
				target = occ
	if target != null:
		attack(companion, target)
		return
	if manhattan(companion.pos, hero.pos) > 1:
		var step := step_toward(companion.pos, hero.pos, companion)
		if step != Vector2i.ZERO:
			companion.pos += step


func enemies_turn() -> void:
	for e: Entity in enemies.duplicate():
		if not e.alive:
			continue
		if hero.hp <= 0:
			return
		var target: Entity = hero
		if companion.alive and manhattan(e.pos, companion.pos) < manhattan(e.pos, hero.pos):
			target = companion
		var dist := manhattan(e.pos, target.pos)
		if dist == 1:
			attack(e, target)
		elif dist <= 6:
			var step := step_toward(e.pos, target.pos, e)
			if step != Vector2i.ZERO:
				e.pos += step
		else:
			var dirs: Array[Vector2i] = []
			dirs.assign(DIRS)
			dirs.shuffle()
			for d in dirs:
				var t := e.pos + d
				if is_tile_free(t, e):
					e.pos = t
					break


func attack(attacker: Entity, defender: Entity) -> void:
	var dmg := attacker.atk + rng.randi_range(0, 2)
	defender.hp -= dmg
	var who := ""
	var verb := "hits"
	if attacker.kind == "hero":
		who = "You"
		verb = "hit"
	elif attacker.kind == "ally":
		who = "Mira"
	else:
		who = "The " + attacker.name
	var target_name := "you"
	if defender.kind == "ally":
		target_name = "Mira"
	elif defender.kind != "hero":
		target_name = "the " + defender.name
	var msg := "%s %s %s for %d." % [who, verb, target_name, dmg]
	if defender.hp <= 0:
		defender.hp = 0
		defender.alive = false
		if defender.kind == "hero":
			msg += " You have fallen..."
		elif defender.kind == "ally":
			msg += " Mira falls!"
		else:
			msg += " It is slain!"
			enemies.erase(defender)
	set_message(msg)


func damage_hero(amount: int) -> void:
	if hero == null:
		return
	hero.hp -= amount
	if hero.hp <= 0:
		hero.hp = 0
		hero.alive = false
		game_over()


# ---------------------------------------------------------------- dungeon

func generate_floor() -> void:
	grid.clear()
	rooms.clear()
	enemies.clear()
	for y in GRID_H:
		var row: Array = []
		row.resize(GRID_W)
		row.fill(WALL)
		grid.append(row)
	var placed := 0
	var tries := 0
	while placed < 10 and tries < 200:
		tries += 1
		var w := rng.randi_range(4, 9)
		var h := rng.randi_range(4, 7)
		var x := rng.randi_range(1, GRID_W - w - 1)
		var y := rng.randi_range(1, GRID_H - h - 1)
		var r := Rect2i(x, y, w, h)
		var ok := true
		for other in rooms:
			if r.grow(1).intersects(other):
				ok = false
				break
		if not ok:
			continue
		rooms.append(r)
		carve_room(r)
		placed += 1
	if rooms.size() < 3:
		generate_floor()
		return
	for i in range(rooms.size() - 1):
		connect_rooms(rooms[i].get_center(), rooms[i + 1].get_center())
	stairs_pos = rooms[rooms.size() - 1].get_center()
	var start := rooms[0].get_center()
	hero.pos = start
	companion.pos = find_free_adjacent(start)
	companion.alive = true
	var count := mini(5 + floor_num, 12)
	var spawned := 0
	var spawn_tries := 0
	while spawned < count and spawn_tries < 500:
		spawn_tries += 1
		var p := Vector2i(rng.randi_range(1, GRID_W - 2), rng.randi_range(1, GRID_H - 2))
		if grid[p.y][p.x] != FLOOR:
			continue
		if manhattan(p, start) < 6:
			continue
		if p == stairs_pos:
			continue
		if entity_at(p) != null:
			continue
		var e := Entity.new()
		if rng.randf() < 0.3:
			e.name = "Dungeon Guard"
			e.kind = "guard"
			e.ch = "G"
			e.color = Color(0.9, 0.3, 0.25)
			e.max_hp = 12 + (floor_num - 1)
			e.atk = 4
		else:
			e.name = "Cave Rat"
			e.kind = "rat"
			e.ch = "r"
			e.color = Color(0.7, 0.6, 0.5)
			e.max_hp = 5 + (floor_num - 1)
			e.atk = 2
		e.hp = e.max_hp
		e.pos = p
		e.alive = true
		enemies.append(e)
		spawned += 1


func carve_room(r: Rect2i) -> void:
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			grid[y][x] = FLOOR


func connect_rooms(a: Vector2i, b: Vector2i) -> void:
	var x := a.x
	var y := a.y
	if rng.randf() < 0.5:
		carve_h_corridor(x, b.x, y)
		x = b.x
		carve_v_corridor(y, b.y, x)
	else:
		carve_v_corridor(y, b.y, x)
		y = b.y
		carve_h_corridor(x, b.x, y)


func carve_h_corridor(x1: int, x2: int, y: int) -> void:
	for x in range(mini(x1, x2), maxi(x1, x2) + 1):
		grid[y][x] = FLOOR


func carve_v_corridor(y1: int, y2: int, x: int) -> void:
	for y in range(mini(y1, y2), maxi(y1, y2) + 1):
		grid[y][x] = FLOOR


func find_free_adjacent(p: Vector2i) -> Vector2i:
	var dirs: Array[Vector2i] = []
	dirs.assign(DIRS)
	dirs.shuffle()
	for d in dirs:
		var t := p + d
		if is_tile_free(t, null):
			return t
	return p


# ---------------------------------------------------------------- helpers

func manhattan(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


func grid_in_bounds(p: Vector2i) -> bool:
	return p.x >= 0 and p.x < GRID_W and p.y >= 0 and p.y < GRID_H


func is_floor(p: Vector2i) -> bool:
	return grid_in_bounds(p) and grid[p.y][p.x] == FLOOR


func entity_at(p: Vector2i) -> Entity:
	if hero != null and hero.alive and hero.pos == p:
		return hero
	if companion != null and companion.alive and companion.pos == p:
		return companion
	for e in enemies:
		if e.alive and e.pos == p:
			return e
	return null


func is_tile_free(p: Vector2i, ignore: Entity) -> bool:
	if not grid_in_bounds(p):
		return false
	if grid[p.y][p.x] != FLOOR:
		return false
	var occ := entity_at(p)
	if occ != null and occ != ignore:
		return false
	return true


func step_toward(from: Vector2i, to: Vector2i, self_ent: Entity) -> Vector2i:
	var dx := to.x - from.x
	var dy := to.y - from.y
	var options: Array[Vector2i] = []
	if absi(dx) >= absi(dy):
		options.append(Vector2i(signi(dx), 0))
		options.append(Vector2i(0, signi(dy)))
	else:
		options.append(Vector2i(0, signi(dy)))
		options.append(Vector2i(signi(dx), 0))
	for o in options:
		if o == Vector2i.ZERO:
			continue
		var t := from + o
		if is_tile_free(t, self_ent):
			return o
	return Vector2i.ZERO


func set_message(m: String) -> void:
	message = m
	if hud_msg != null:
		hud_msg.text = m


func update_hud() -> void:
	hud_floor.text = "Floor %d" % floor_num
	if hero != null:
		hud_hero_hp.text = "Aldric  %d/%d HP" % [hero.hp, hero.max_hp]
	if companion != null:
		if companion.alive:
			hud_ally_hp.text = "Mira  %d/%d HP" % [companion.hp, companion.max_hp]
		else:
			hud_ally_hp.text = "Mira  fallen"


func update_camera() -> void:
	if camera != null and hero != null:
		camera.position = Vector2(hero.pos.x * TILE + TILE / 2, hero.pos.y * TILE + TILE / 2)


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	if grid.is_empty():
		return
	var font := ThemeDB.fallback_font
	for y in GRID_H:
		for x in GRID_W:
			var rect := Rect2(Vector2(x * TILE, y * TILE), Vector2(TILE, TILE))
			if grid[y][x] == WALL:
				draw_rect(rect, Color(0.23, 0.19, 0.16))
			else:
				draw_rect(rect, Color(0.11, 0.10, 0.09))
	draw_string(font, Vector2(stairs_pos.x * TILE, stairs_pos.y * TILE + 25), ">", HORIZONTAL_ALIGNMENT_CENTER, TILE, 26, Color(1.0, 0.8, 0.2))
	for e in enemies:
		if e.alive:
			draw_entity(font, e)
	if companion != null and companion.alive:
		draw_entity(font, companion)
	if hero != null and hero.alive:
		draw_entity(font, hero)


func draw_entity(font: Font, e: Entity) -> void:
	draw_string(font, Vector2(e.pos.x * TILE, e.pos.y * TILE + 25), e.ch, HORIZONTAL_ALIGNMENT_CENTER, TILE, 26, e.color)


# ---------------------------------------------------------------- input

func _unhandled_input(event: InputEvent) -> void:
	if state != State.PLAYING:
		return
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo:
			match k.keycode:
				KEY_UP, KEY_W:
					hero_move(Vector2i(0, -1))
				KEY_DOWN, KEY_S:
					hero_move(Vector2i(0, 1))
				KEY_LEFT, KEY_A:
					hero_move(Vector2i(-1, 0))
				KEY_RIGHT, KEY_D:
					hero_move(Vector2i(1, 0))
				KEY_SPACE, KEY_PERIOD:
					wait_turn()


# ---------------------------------------------------------------- UI

func make_label(pos: Vector2, size: Vector2, font_size: int, align: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.position = pos
	l.size = size
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", font_size)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func make_pad_button(text: String, pos: Vector2, size: Vector2) -> Button:
	var b := Button.new()
	b.text = text
	b.position = pos
	b.size = size
	b.add_theme_font_size_override("font_size", 26)
	b.focus_mode = Control.FOCUS_NONE
	dpad.add_child(b)
	return b


func make_screen() -> Dictionary:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.02, 0.02, 0.94)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)
	var title := Label.new()
	title.position = Vector2(40, 340)
	title.size = Vector2(640, 80)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 52)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(title)
	var body := Label.new()
	body.position = Vector2(70, 450)
	body.size = Vector2(580, 300)
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 22)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(body)
	var button := Button.new()
	button.position = Vector2(210, 800)
	button.size = Vector2(300, 76)
	button.add_theme_font_size_override("font_size", 28)
	button.focus_mode = Control.FOCUS_NONE
	root.add_child(button)
	canvas.add_child(root)
	return {"root": root, "title": title, "body": body, "button": button}


func build_ui() -> void:
	canvas = CanvasLayer.new()
	add_child(canvas)

	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(hud)
	hud_hero_hp = make_label(Vector2(16, 12), Vector2(360, 34), 24, HORIZONTAL_ALIGNMENT_LEFT)
	hud.add_child(hud_hero_hp)
	hud_ally_hp = make_label(Vector2(16, 50), Vector2(360, 34), 24, HORIZONTAL_ALIGNMENT_LEFT)
	hud.add_child(hud_ally_hp)
	hud_floor = make_label(Vector2(540, 12), Vector2(164, 34), 24, HORIZONTAL_ALIGNMENT_RIGHT)
	hud.add_child(hud_floor)
	hud_msg = make_label(Vector2(16, 872), Vector2(688, 64), 22, HORIZONTAL_ALIGNMENT_CENTER)
	hud_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hud.add_child(hud_msg)

	dpad = Control.new()
	dpad.set_anchors_preset(Control.PRESET_FULL_RECT)
	dpad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(dpad)
	var up_btn := make_pad_button("Up", Vector2(150, 960), Vector2(88, 88))
	up_btn.pressed.connect(hero_move.bind(Vector2i(0, -1)))
	var left_btn := make_pad_button("Left", Vector2(54, 1056), Vector2(88, 88))
	left_btn.pressed.connect(hero_move.bind(Vector2i(-1, 0)))
	var right_btn := make_pad_button("Right", Vector2(246, 1056), Vector2(88, 88))
	right_btn.pressed.connect(hero_move.bind(Vector2i(1, 0)))
	var down_btn := make_pad_button("Down", Vector2(150, 1152), Vector2(88, 88))
	down_btn.pressed.connect(hero_move.bind(Vector2i(0, 1)))
	var wait_btn := make_pad_button("Wait", Vector2(556, 1056), Vector2(120, 88))
	wait_btn.pressed.connect(wait_turn)

	var t := make_screen()
	screen_title = t["root"]
	(t["title"] as Label).text = "EMBERDEEP DELVE"
	(t["body"] as Label).text = "A tiny delve into the deep halls.\n\nMove with WASD or arrow keys, or the on-screen pad.\nBump into foes to attack. Find the stairs (>) to descend.\nYour companion Mira fights beside you."
	(t["button"] as Button).text = "Enter the Dungeon"
	(t["button"] as Button).pressed.connect(start_game)

	var c := make_screen()
	screen_camp = c["root"]
	(c["title"] as Label).text = "Camp"
	camp_body = c["body"]
	camp_button = c["button"]
	camp_button.text = "Descend Deeper"
	camp_button.pressed.connect(descend)

	var o := make_screen()
	screen_over = o["root"]
	(o["title"] as Label).text = "You Have Fallen"
	over_body = o["body"]
	(o["button"] as Button).text = "Delve Again"
	(o["button"] as Button).pressed.connect(start_game)


func show_only(screen: Control) -> void:
	screen_title.visible = false
	screen_camp.visible = false
	screen_over.visible = false
	var in_game := screen == null
	hud.visible = in_game
	dpad.visible = in_game
	if screen != null:
		screen.visible = true
