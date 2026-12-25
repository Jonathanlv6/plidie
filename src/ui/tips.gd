class_name Tips
extends RefCounted
## The short messages. Each shows the first time its thing appears, one at a time,
## and stays until the player acts. At most eight words.

## id -> [text, what to point at: a peg type, "bucket", "bar" or ""]
const TEXT := {
	"move": ["Move the ball, then click!", ""],
	"push": ["Press left or right to push the ball!", ""],
	"bucket": ["Land in the bucket to keep your coins!", "bucket"],
	"fire": ["Fire! This ball's coins are gone.", ""],
	"bar": ["Fill the bar before your balls run out!", "bar"],
	"gold": ["Gold pegs give 5 coins!", "gold"],
	"pink": ["Pink pegs double the ball's coins!", "pink"],
	"bumper": ["Bumpers bounce the ball: +1 coin!", "bumper"],
	"big_gold": ["Big gold pegs give 10 coins!", "big_gold"],
	"choose": ["Double it? The bucket gets smaller!", ""],
	"double": ["Miss the bucket and these coins are gone!", "bucket"],
}

static func text(id: String, pad: bool) -> String:
	return "Move the ball, then press A!" if id == "move" and pad else TEXT[id][0]

## The tip for a ball that waits in the launcher, or "".
static func for_aim(game: GameState, seen: Array[String], burned: bool) -> String:
	var types := game.pegs.values()
	for e in BoardDef.cells(game.level):
		types.append(e.type)
	for id: String in ["move", "double", "pink", "bumper", "big_gold", "fire", "bucket", "gold", "bar"]:
		if id in seen or (id == "double" and not game.doubling) or (id == "fire" and not burned) or (id in ["pink", "bumper", "big_gold", "gold"] and id not in types):
			continue
		return id
	return ""
