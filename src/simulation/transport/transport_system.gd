class_name TransportSystem
extends RefCounted

const RoadGraphClass = preload("res://src/geometry/road_graph.gd")

var graph = RoadGraphClass.new()
var metrics: Dictionary = {"nodes": 0, "edges": 0, "intersections": 0, "connected": false}


func rebuild(roads: Array) -> void:
	graph.rebuild(roads)
	metrics = graph.summary()
	metrics["connected"] = _largest_component_size() == graph.nodes.size() and graph.nodes.size() > 0


func route(start_position: Vector2, end_position: Vector2) -> Dictionary:
	return graph.shortest_path(start_position, end_position)


func _largest_component_size() -> int:
	var visited: Dictionary = {}
	var largest: int = 0
	for start_node in graph.nodes:
		if visited.has(start_node):
			continue
		var queue: Array = [int(start_node)]
		visited[start_node] = true
		var size: int = 0
		while not queue.is_empty():
			var node_id: int = int(queue.pop_front())
			size += 1
			for edge_id in graph.adjacency.get(node_id, []):
				var edge: Dictionary = graph.edges[edge_id]
				var neighbor: int = int(edge["b"]) if int(edge["a"]) == node_id else int(edge["a"])
				if not visited.has(neighbor):
					visited[neighbor] = true
					queue.append(neighbor)
		largest = maxi(largest, size)
	return largest

