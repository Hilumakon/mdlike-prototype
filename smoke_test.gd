extends SceneTree
## Headless smoke test for Emberdeep Delve.
## Loads the main scene, starts a game with a fixed seed, simulates moves,
## checks combat, stairs/camp, descend, and game-over restart.
## Run: <godot> --headless --path <project> -s res://smoke_test.gd

var failures := 0
var main: Node = null


func check(cond: bool, msg: String) -> void:
	if cond:
		print("[SMOKE OK] ", msg)
	else:
		failures += 1
		printerr("[SMOKE FAIL] ", msg)


func _init() -> void:
	run.call_deferred()


func run() -> void:
	await process_frame
	await process_frame
	var scene: PackedScene = load("res://main.tscn")
	main = scene.instantiate()
	root.add_child(main)
	await process_frame
	main.rng.seed = 424242
	main.start_game()
	await process_frame
	check(main.state_name() == "PLAYING", "state is PLAYING after start_game")
	check(main.floor_num == 1, "floor is 1")
	check(main.hero != null and main.hero.hp == 20, "hero starts at 20 HP")
	check(main.companion != null and main.companion.alive, "companion alive at start")
	check(main.enemies.size() > 0, "enemies spawned (%d)" % main.enemies.size())
	check(main.is_floor(main.hero.pos), "hero starts on a floor tile")
	check(main.is_floor(main.stairs_pos), "stairs on a floor tile")
	check(main.stairs_pos != main.hero.pos, "stairs not on hero start")

	# Combat: teleport a rat next to the hero and bump-attack it.
	var rat = null
	for e in main.enemies:
		if e.kind == "rat":
			rat = e
			break
	if rat != null:
		var placed := false
		for d in main.DIRS:
			var t: Vector2i = main.hero.pos + d
			if main.is_tile_free(t, rat):
				rat.pos = t
				placed = true
				var hp_before: int = rat.hp
				main.hero_move(d)
				check(rat.hp < hp_before or not rat.alive, "bump attack damaged the rat")
				break
		check(placed, "found a free tile next to hero for combat test")
	else:
		check(false, "a rat exists for the combat test")

	# Random play: 50 moves, asserting invariants after each one.
	var dirs: Array = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for i in range(50):
		if main.state_name() == "CAMP":
			main.descend()
		if main.state_name() == "GAME_OVER":
			break
		var d: Vector2i = dirs[main.rng.randi_range(0, 3)]
		main.hero_move(d)
		check(main.hero.hp >= 0, "hero hp non-negative after move %d" % i)
		check(main.grid_in_bounds(main.hero.pos), "hero in bounds after move %d" % i)
		check(main.is_floor(main.hero.pos), "hero on floor tile after move %d" % i)
		if main.companion.alive:
			check(main.is_floor(main.companion.pos), "companion on floor tile after move %d" % i)

	# Stairs: clear any blocker off the stairs, step onto them, check camp + descend.
	if main.state_name() == "PLAYING":
		var occ = main.entity_at(main.stairs_pos)
		if occ != null and occ != main.hero:
			for tries in range(200):
				var p := Vector2i(main.rng.randi_range(1, 46), main.rng.randi_range(1, 30))
				if main.is_tile_free(p, occ):
					occ.pos = p
					break
		var stepped := false
		for d in main.DIRS:
			var t: Vector2i = main.stairs_pos + d
			if main.is_tile_free(t, null):
				main.hero.pos = t
				main.hero_move(-d)
				stepped = true
				break
		check(stepped, "found a free tile next to the stairs")
		check(main.state_name() == "CAMP", "stepping on stairs opens camp")
		var floor_before: int = main.floor_num
		main.descend()
		check(main.state_name() == "PLAYING", "descend returns to play")
		check(main.floor_num == floor_before + 1, "floor incremented after descend")
		check(main.enemies.size() > 0, "new floor has enemies")

	# Game over + restart.
	if main.state_name() != "GAME_OVER":
		main.hero.hp = 1
		main.damage_hero(5)
	check(main.state_name() == "GAME_OVER", "lethal damage triggers game over")
	main.start_game()
	check(main.state_name() == "PLAYING", "restart returns to play")
	check(main.floor_num == 1, "restart resets to floor 1")
	check(main.hero.hp == 20, "restart restores hero HP")

	if failures == 0:
		print("SMOKE TEST PASSED")
	else:
		printerr("SMOKE TEST FAILED with %d failure(s)" % failures)
	quit(0 if failures == 0 else 1)
