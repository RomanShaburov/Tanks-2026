extends RefCounted

const SPECIALS := {
	"heavy_cavalry": {"name": "ТЯЖЁЛАЯ КАВАЛЕРИЯ", "desc": "На поле боя появляются только тяжёлые танки."},
	"kamikaze_swarm": {"name": "РОЙ КАМИКАДЗЕ", "desc": "Шанс появления камикадзе утроен."},
	"soft_ground": {"name": "РЫХЛЫЙ ГРУНТ", "desc": "Вне дороги скорость игрока и врагов снижается на 25%."},
	"ambush": {"name": "ЗАСАДА", "desc": "Лёгкие танки и разведчики появляются вдвое чаще."},
	"emp_interference": {"name": "ЭМИ-ПОМЕХИ", "desc": "Неуязвимость при получении урона не появляется."},
}

static func available(wave: int) -> Array:
	if wave % 5 != 4: return []
	var result: Array = SPECIALS.keys()
	if wave < 8: result.erase("kamikaze_swarm")
	return result

static func choose(wave: int, previous: String) -> String:
	var options = available(wave)
	options.erase(previous)
	return "" if options.is_empty() else str(options[randi() % options.size()])

static func candidates(pool: Array, wave: int, points: float, special: String) -> Array:
	return pool.filter(func(entry):
		if wave < entry.min_wave or entry.cost > points: return false
		if special != "heavy_cavalry": return true
		return entry.res.get_file() in ["enemy_heavy.tres", "enemy_triple.tres", "enemy_defender.tres"]
	)

static func weight(entry: Dictionary, special: String, wave: int) -> float:
	var file: String = entry.res.get_file()
	if file == "enemy_defender.tres":
		return 0.5 if wave < 20 else 1.0
	if special == "kamikaze_swarm" and file == "enemy_kamikaze.tres": return 3
	if special == "ambush" and file in ["enemy_light.tres", "enemy_scout.tres"]: return 2
	return 1

static func pick(pool: Array, special: String, wave: int) -> Dictionary:
	var total := 0.0
	for entry in pool: total += weight(entry, special, wave)
	var ticket := randf_range(0.0, total)
	for entry in pool:
		ticket -= weight(entry, special, wave)
		if ticket < 0: return entry
	return pool.back()
