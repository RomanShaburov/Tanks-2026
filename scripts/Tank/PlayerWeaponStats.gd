extends RefCounted

# Порядок соответствует идентификаторам пушек, цветов и снарядов в сохранениях.
const GUNS = [
	{"id": 0, "name": "Легкая пушка", "price": 2000, "dmg_mod": 0.70, "rof": 0.65, "file": "Gun_01"},
	{"id": 1, "name": "Средняя пушка", "price": 0, "dmg_mod": 1.00, "rof": 1.00, "file": "Gun_03"},
	{"id": 2, "name": "Тяжелая пушка", "price": 7000, "dmg_mod": 2.30, "rof": 1.80, "file": "Gun_08"},
	{"id": 3, "name": "Облегченная пушка", "price": 5500, "dmg_mod": 1.15, "rof": 0.90, "file": "Gun_04"},
	{"id": 4, "name": "Утяжеленная пушка", "price": 5500, "dmg_mod": 1.40, "rof": 1.15, "file": "Gun_07"}
]
const COLOR_RELOAD = [0.0, 0.10, 0.05]
const AMMO_DAMAGE = [25, 35, 15, 30, 26, 22]

static func reload_time(gun: int, color: int) -> float:
	return maxf(0.1, GUNS[gun].rof + COLOR_RELOAD[color])
