class_name Entity
extends RefCounted
## A single actor on the dungeon grid: the hero, the companion, or an enemy.
## Kept deliberately plain (data only); all behaviour lives in main.gd.

var name: String = ""
var kind: String = "" # "hero", "ally", "rat", "guard"
var ch: String = "?"
var color: Color = Color.WHITE
var pos: Vector2i = Vector2i.ZERO
var hp: int = 1
var max_hp: int = 1
var atk: int = 1
var alive: bool = true
