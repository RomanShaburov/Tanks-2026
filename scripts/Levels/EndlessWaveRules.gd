extends RefCounted

const SPECIALS := {
	"heavy_cavalry": {"name": "ТЯЖЁЛАЯ КАВАЛЕРИЯ", "desc": "Тяжёлые, средние танки и защитники появляются вдвое чаще."},
	"kamikaze_swarm": {"name": "РОЙ КАМИКАДЗЕ", "desc": "Шанс появления камикадзе утроен."},
	"soft_ground": {"name": "РЫХЛЫЙ ГРУНТ", "desc": "Вне дороги скорость игрока и врагов снижается на 25%."},
	"ambush": {"name": "ЗАСАДА", "desc": "Лёгкие танки и разведчики появляются вдвое чаще."},
	"emp_interference": {"name": "ЭМИ-ПОМЕХИ", "desc": "Неуязвимость при получении урона не появляется."},
	"ammo_crisis": {"name": "СНАРЯДНЫЙ КРИЗИС", "desc": "С вероятностью 20% игрок стреляет холостым снарядом."},
	"rifled_barrels": {"name": "НАРЕЗНЫЕ СТВОЛЫ", "desc": "Дальность стрельбы противников увеличивается на 20%."},
	"broken_electronics": {"name": "СЛОМАННАЯ ЭЛЕКТРОНИКА", "desc": "Автодоводка танка выведена из строя."},
}

static func available(wave: int, aim_assist_enabled: bool = true) -> Array:
	if wave % 5 != 4: return []
	var result: Array = SPECIALS.keys()
	if wave < 8: result.erase("kamikaze_swarm")
	if not aim_assist_enabled: result.erase("broken_electronics")
	return result

static func choose(wave: int, previous: Array, aim_assist_enabled: bool = true) -> Array[String]:
	var options = available(wave, aim_assist_enabled)
	for special in previous: options.erase(special)
	var result: Array[String] = []
	var count := 2 if wave >= 24 else 1
	while not options.is_empty() and result.size() < count:
		var index := randi() % options.size()
		result.append(str(options.pop_at(index)))
	return result

static func candidates(pool: Array, wave: int, points: float) -> Array:
	return pool.filter(func(entry):
		return wave >= entry.min_wave and entry.cost <= points
	)

static func weight(entry: Dictionary, specials: Array, wave: int) -> float:
	var file: String = entry.res.get_file()
	var result := (0.5 if wave < 20 else 1.0) if file == "enemy_defender.tres" else 1.0
	if "heavy_cavalry" in specials and file in ["enemy_heavy.tres", "enemy_medium.tres", "enemy_defender.tres"]: result *= 2.0
	if "kamikaze_swarm" in specials and file == "enemy_kamikaze.tres": result *= 3.0
	if "ambush" in specials and file in ["enemy_light.tres", "enemy_scout.tres"]: result *= 2.0
	return result

static func pick(pool: Array, specials: Array, wave: int) -> Dictionary:
	var total := 0.0
	for entry in pool: total += weight(entry, specials, wave)
	var ticket := randf_range(0.0, total)
	for entry in pool:
		ticket -= weight(entry, specials, wave)
		if ticket < 0: return entry
	return pool.back()
