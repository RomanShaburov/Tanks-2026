extends RefCounted

# Cluster projected HUD positions, keeping each group compact even in a dense ring.
static func build(markers: Array, radius: float) -> Array:
	if markers.size() < 3: return markers
	var groups: Array = []
	var grid: Dictionary = {}
	var radius_squared := radius * radius
	for marker in markers:
		var point: Vector2 = marker.position
		var cell := Vector2i(floori(point.x / radius), floori(point.y / radius))
		var nearest := -1
		var nearest_distance := INF
		for y in range(cell.y - 1, cell.y + 2):
			for x in range(cell.x - 1, cell.x + 2):
				for index in grid.get(Vector2i(x, y), []):
					var group: Dictionary = groups[index]
					var span: Vector2 = group.max_pos.max(point) - group.min_pos.min(point)
					if span.length_squared() > radius_squared: continue
					var distance := point.distance_squared_to(group.position_sum / group.members.size())
					if distance < nearest_distance:
						nearest = index
						nearest_distance = distance
		if nearest == -1:
			var index := groups.size()
			groups.append({
				"members": [marker], "position_sum": point,
				"direction_sum": marker.direction, "scale_sum": marker.scale,
				"min_pos": point, "max_pos": point,
			})
			if not grid.has(cell): grid[cell] = []
			grid[cell].append(index)
		else:
			var group: Dictionary = groups[nearest]
			group.members.append(marker)
			group.position_sum += point
			group.direction_sum += marker.direction
			group.scale_sum += marker.scale
			group.min_pos = group.min_pos.min(point)
			group.max_pos = group.max_pos.max(point)
	var result: Array = []
	for group in groups:
		var count: int = group.members.size()
		if count < 3:
			result.append_array(group.members)
		else:
			result.append({
				"position": group.position_sum / count,
				"direction": group.direction_sum.normalized(),
				"scale": group.scale_sum / count, "count": count,
			})
	return result
