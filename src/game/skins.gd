class_name Skins
## The looks a ball can have. They never change how it moves.

static func all() -> Array:
	return GameData.rules().skins

static func by_id(id: String) -> Dictionary:
	for s: Dictionary in all():
		if s.id == id:
			return s
	return all()[0]

static func view(skin: Dictionary, radius_px: float) -> BallView:
	return BallView.create(skin.material, skin.get("finish", ""), int(skin.get("pattern", 0)), 0.02, radius_px)

## Ids open to a player who has finished this many levels in one game, and this many games.
static func open_ids(levels: int, games: int) -> Array[String]:
	var out: Array[String] = []
	for s: Dictionary in all():
		if (s.has("level") and levels < int(s.level)) or (s.has("games") and games < int(s.games)):
			continue
		out.append(s.id)
	return out

static func how(skin: Dictionary) -> String:
	if skin.has("games"):
		return "Win the game" if int(skin.games) == 1 else "Win %d games" % skin.games
	return "Finish level %d" % skin.get("level", 0)
