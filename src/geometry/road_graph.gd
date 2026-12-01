class_name RoadGraph
extends RefCounted

const MERGE_EPSILON := 0.18
const INTERSECTION_EPSILON := 0.0001

var nodes: Dictionary = {}
var edges: Dictionary = {}
var adjacency: Dictionary = {}
var source_road_edges: Dictionary = {}
var intersection_count: int = 0
var _next_node_id: int = 1
var _next_edge_id: int = 1


func rebuild(roads: Array) -> void:
	nodes.clear()
	edges.clear()
	adjacency.clear()
	source_road_edges.clear()
	intersection_count = 0
	_next_node_id = 1
	_next_edge_id = 1
	var segments: Array = _collect_segments(roads)
	var splits: Array = []
	for _index in range(segments.size()):
		splits.append([0.0, 1.0])
	for first_index in range(segments.size()):
		for second_index in range(first_index + 1, segments.size()):
			var first: Dictionary = segments[first_index]
			var second: Dictionary = segments[second_index]
			var hit: Dictionary = _segment_intersection(first["a"], first["b"], second["a"], second["b"])
			if hit.get("ok", false):
				_splits_add_unique(splits[first_index], float(hit["t"]))
				_splits_add_unique(splits[second_index], float(hit["u"]))
	for segment_index in range(segments.size()):
		var segment: Dictionary = segments[segment_index]
		var amounts: Array = splits[segment_index]
		amounts.sort()
		for amount_index in range(amounts.size() - 1):
			var start_amount: float = float(amounts[amount_index])
			var end_amount: float = float(amounts[amount_index + 1])
			if end_amount - start_amount < 0.0005:
				continue
			var start: Vector2 = Vector2(segment["a"]).lerp(Vector2(segment["b"]), start_amount)
			var end: Vector2 = Vector2(segment["a"]).lerp(Vector2(segment["b"]), end_amount)
			if start.distance_to(end) < 0.05:
				continue
			var start_node: int = _find_or_create_node(start)
			var end_node: int = _find_or_create_node(end)
			_add_edge(start_node, end_node, int(segment["road_id"]), start, end)
	for node_id in adjacency:
		if adjacency[node_id].size() > 2:
			intersection_count += 1


func _collect_segments(roads: Array) -> Array:
	var result: Array = []
	for road in roads:
		var points: Array = road.get("points", [])
		for index in range(points.size() - 1):
			var a: Vector2 = points[index]
			var b: Vector2 = points[index + 1]
			if a.distance_squared_to(b) > 0.0025:
				result.append({"road_id": int(road["id"]), "segment": index, "a": a, "b": b})
	return result


func _segment_intersection(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> Dictionary:
	var first_delta: Vector2 = b - a
	var second_delta: Vector2 = d - c
	var denominator: float = first_delta.cross(second_delta)
	if absf(denominator) < INTERSECTION_EPSILON:
		return {"ok": false}
	var offset: Vector2 = c - a
	var t: float = offset.cross(second_delta) / denominator
	var u: float = offset.cross(first_delta) / denominator
	if t < -INTERSECTION_EPSILON or t > 1.0 + INTERSECTION_EPSILON:
		return {"ok": false}
	if u < -INTERSECTION_EPSILON or u > 1.0 + INTERSECTION_EPSILON:
		return {"ok": false}
	return {"ok": true, "t": clampf(t, 0.0, 1.0), "u": clampf(u, 0.0, 1.0), "point": a + first_delta * t}


func _splits_add_unique(values: Array, value: float) -> void:
	for existing in values:
		if absf(float(existing) - value) < 0.0005:
			return
	values.append(clampf(value, 0.0, 1.0))


func _find_or_create_node(position: Vector2) -> int:
	for node_id in nodes:
		if Vector2(nodes[node_id]["position"]).distance_to(position) <= MERGE_EPSILON:
			return int(node_id)
	var node_id: int = _next_node_id
	_next_node_id += 1
	nodes[node_id] = {"id": node_id, "position": position}
	adjacency[node_id] = []
	return node_id


func _add_edge(start_node: int, end_node: int, road_id: int, start: Vector2, end: Vector2) -> void:
	if start_node == end_node:
		return
	var edge_id: int = _next_edge_id
	_next_edge_id += 1
	var edge: Dictionary = {
		"id": edge_id,
		"road_id": road_id,
		"a": start_node,
		"b": end_node,
		"start": start,
		"end": end,
		"length": start.distance_to(end),
	}
	edges[edge_id] = edge
	adjacency[start_node].append(edge_id)
	adjacency[end_node].append(edge_id)
	if not source_road_edges.has(road_id):
		source_road_edges[road_id] = []
	source_road_edges[road_id].append(edge_id)


func nearest_node(position: Vector2) -> int:
	var best_id: int = -1
	var best_distance: float = INF
	for node_id in nodes:
		var distance: float = Vector2(nodes[node_id]["position"]).distance_squared_to(position)
		if distance < best_distance:
			best_distance = distance
			best_id = int(node_id)
	return best_id


func shortest_path(start_position: Vector2, end_position: Vector2) -> Dictionary:
	var start_node: int = nearest_node(start_position)
	var end_node: int = nearest_node(end_position)
	if start_node < 0 or end_node < 0:
		return {"ok": false, "nodes": [], "edges": [], "length": 0.0}
	var distances: Dictionary = {start_node: 0.0}
	var previous_node: Dictionary = {}
	var previous_edge: Dictionary = {}
	var unvisited: Dictionary = {}
	for node_id in nodes:
		unvisited[node_id] = true
	while not unvisited.is_empty():
		var current: int = -1
		var current_distance: float = INF
		for node_id in unvisited:
			var candidate: float = float(distances.get(node_id, INF))
			if candidate < current_distance:
				current_distance = candidate
				current = int(node_id)
		if current < 0 or current_distance == INF:
			break
		unvisited.erase(current)
		if current == end_node:
			break
		for edge_id in adjacency.get(current, []):
			var edge: Dictionary = edges[edge_id]
			var neighbor: int = int(edge["b"]) if int(edge["a"]) == current else int(edge["a"])
			if not unvisited.has(neighbor):
				continue
			var candidate_distance: float = current_distance + float(edge["length"])
			if candidate_distance < float(distances.get(neighbor, INF)):
				distances[neighbor] = candidate_distance
				previous_node[neighbor] = current
				previous_edge[neighbor] = int(edge_id)
	if not distances.has(end_node):
		return {"ok": false, "nodes": [], "edges": [], "length": 0.0}
	var node_path: Array = [end_node]
	var edge_path: Array = []
	var cursor: int = end_node
	while cursor != start_node:
		if not previous_node.has(cursor):
			return {"ok": false, "nodes": [], "edges": [], "length": 0.0}
		edge_path.push_front(int(previous_edge[cursor]))
		cursor = int(previous_node[cursor])
		node_path.push_front(cursor)
	return {"ok": true, "nodes": node_path, "edges": edge_path, "length": float(distances[end_node])}


func summary() -> Dictionary:
	return {"nodes": nodes.size(), "edges": edges.size(), "intersections": intersection_count}

