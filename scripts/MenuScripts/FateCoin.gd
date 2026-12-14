extends Node2D

signal landed

const SKULL = preload("res://assets/fate/skull.png")
const WINGS = preload("res://assets/fate/wings.png")
const IMPACTS = [2.92, 3.60, 4.00]
const DURATION := 4.48
const FAR := 137.0
const NEAR := 282.0
var elapsed := 0.0
var won := false

func _process(delta):
	var previous := elapsed
	elapsed += delta
	if previous < IMPACTS[2] and elapsed >= IMPACTS[2]:
		landed.emit()
	queue_redraw()

func _draw():
	var t := elapsed
	var depth := 0.0
	var turn := 0.0
	var roll := 0.0
	# Half turns: even faces show the skull throughout the slow apex.
	if t < 1.12:
		var u := t / 1.12
		depth = 0.968 * (2.0 * u - u * u)
		turn = 3.87 * (1.0 - pow(1.0 - u, 1.62))
		roll = lerpf(-0.27, -0.11, depth)
	elif t < 2.04:
		var u := (t - 1.12) / 0.92
		depth = 0.968 + 0.032 * pow(sin(PI * u), 2)
		turn = 3.87 + 0.26 * u
		roll = lerpf(-0.11, 0.11, u)
	elif t < IMPACTS[0]:
		var u := (t - 2.04) / (IMPACTS[0] - 2.04)
		depth = 0.968 * (1.0 - u * u)
		turn = 4.13 + 3.87 * (0.065 * u + 0.935 * pow(u, 1.5))
		roll = 0.11 * (1.0 - u)
	elif t < IMPACTS[2]:
		var i := 0 if t < IMPACTS[1] else 1
		var u: float = (t - IMPACTS[i]) / (IMPACTS[i+1] - IMPACTS[i])
		var arc := 4.0 * u * (1.0 - u)
		depth = (0.61 if i == 0 else 0.285) * arc
		turn = 8.0 + 2.0 * i + (1.0 if won and i == 1 else 2.0) * u
		roll = arc * (-0.13 if i == 0 else 0.065)
	else:
		var u := clampf((t - IMPACTS[2]) / (DURATION - IMPACTS[2]), 0, 1)
		turn = (11.0 if won else 12.0) + 0.067 * sin(TAU * u * 1.5) * (1.0 - u) * (1.0 - u)
		if won: _draw_rays(smoothstep(0, 1, u))
	var tilt := cos(PI * turn)
	for i in IMPACTS.size():
		if tilt >= 0: break
		var u: float = (t - IMPACTS[i]) / 0.38
		if u < 0 or u >= 0.96: continue
		var radius := FAR + (2.0 * u - u * u) * (165 - i * 48)
		var tint := Color(1, 0.91, 0.61, (1-u)*(1-u))
		draw_arc(Vector2.ZERO, radius, 0, TAU, 96, tint, 3.0, true)
		for j in 16:
			var offset := Vector2.from_angle(j * TAU / 16 + i * 0.18)
			_star(offset * (radius + u * (14 + j%4 * 18)), 7 * (1-u), tint)
	# Project onto the fixed screen center. The two rebounds only change depth.
	var r := FAR / (1.0 - depth * (1.0 - FAR / NEAR))
	var thickness := 0.105 * r * sin(PI * turn) * signf(tilt)
	draw_set_transform(Vector2.ZERO, roll)
	if absf(thickness) > 0.6:
		for i in 48:
			var angle := PI * (i + 0.5) / 48.0
			var x := r * cos(angle)
			var y := r * absf(tilt) * sin(angle) * signf(thickness)
			var width := r * sin(angle) * PI / 48.0 + 1
			var edge := Color("bd6916") if i%2 else Color("ffce56")
			if tilt >= 0: edge = Color("252932") if i%2 else Color("545965")
			draw_rect(Rect2(x - width/2, y - absf(thickness), width, 2 * absf(thickness)), edge)
	draw_set_transform(Vector2(0, -thickness).rotated(roll), roll)
	var half := Vector2(r, r * absf(tilt)) * 1.024
	var texture = SKULL if tilt >= 0 else WINGS
	draw_texture_rect(texture, Rect2(-half, half * 2), false, Color.WHITE.darkened((1 - absf(tilt)) * 0.35))
	draw_set_transform(Vector2.ZERO)
	if t >= DURATION:
		var y := 240.0 + 7.0 * sin((t - DURATION) * TAU / 3.2)
		draw_colored_polygon(PackedVector2Array([Vector2(-21,y-10),Vector2(21,y-10),Vector2(0,y+13)]),Color.WHITE)

func _star(at: Vector2, radius: float, color: Color):
	var points := PackedVector2Array()
	for i in 8:
		points.append(at + Vector2.from_angle(i * PI/4) * radius * (1.0 if i%2 == 0 else 0.25))
	draw_colored_polygon(points, color)

func _draw_rays(amount: float):
	var color := Color("fae889")
	color.a = amount * 0.36
	var transparent := Color(color, 0)
	for i in 28:
		var direction := Vector2.from_angle(i * TAU / 28 + elapsed * 0.115)
		var side := direction.orthogonal() * 15
		draw_polygon(PackedVector2Array([direction*98,direction*256+side,direction*256-side]),PackedColorArray([color,transparent,transparent]))
		if i%2 == 0:
			_star(direction * (172 + i%5 * 12), 10 + 5*sin(elapsed*5+i), Color("fffbc8"))
