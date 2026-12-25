class_name FaunaTest
extends RefCounted
## Test (--life_check[=SECONDS]): watches every animal near the diver frame by frame and tells,
## for each kind, in how many of its steps a part of its body was in the ground, in rock, in a
## coral, in another animal or in the diver, and the jumps it made. An animal says where its
## body is with spine(): points from the snout to the tail; and girth(): how thick it is (m).
## With --log it prints the first of each; with --life_trace=FILE it writes down every step of
## each animal (frame, name, kind, what it does, its spine), for a drawing of where they went.

const NEAR := 60.0

var _last := {}          # of each animal, where it was, and when
var _now := 0.0
var _n := {}             # kind -> counts
var _said := {}
var _ray := PhysicsRayQueryParameters3D.new()
var _log := false
var _trace: FileAccess


func _init(log_all := false, trace := "") -> void:
	_log = log_all
	if trace != "":
		_trace = FileAccess.open(trace, FileAccess.WRITE)
	_ray.hit_back_faces = true


func watch(game: Game, delta: float) -> void:
	_now += delta
	var space := game.get_world_3d().direct_space_state
	var diver := game.player.global_position
	var all: Array[Node3D] = []
	for group: String in ["sea_creatures", "reef_fish", "dwellers", "iguanas", "cave_sharks", "wraiths"]:
		for n: Node3D in game.get_tree().get_nodes_in_group(group):
			if n.is_visible_in_tree() and n.global_position.distance_to(diver) < NEAR:
				all.append(n)
	var spines: Array[PackedVector3Array] = []
	for n in all:
		spines.append(n.call("spine"))
	for i in all.size():
		var n := all[i]
		var sp := spines[i]
		var thick: float = n.call("girth")
		var kind: String = n.call("kind_name")
		var c: Dictionary = _n.get_or_add(kind, {"steps": 0, "ground": 0, "deep": 0.0, "rock": 0, "coral": 0, "other": 0, "diver": 0, "jump": 0, "states": {}})
		c["steps"] += 1
		var st: String = n.call("doing")
		c["states"][st] = float((c["states"] as Dictionary).get(st, 0.0)) + delta
		if _trace:
			var line := "%d %s %s %s" % [game.get("_frame"), n.name, kind.replace(" ", "_"), st]
			for q in sp:
				line += " %.3f %.3f %.3f" % [q.x, q.y, q.z]
			_trace.store_line(line)
		var sunk := 0.0
		var part := 0
		for k in sp.size():
			var under := Seabed.ground_y(sp[k].x, sp[k].z) - sp[k].y if st != "buried" else 0.0
			if under > sunk:
				sunk = under
				part = k
		if sunk > 0.03 and Caves.near(sp[part], 0.5).is_empty():      # (a cave lies under the seabed)
			c["ground"] += 1
			c["deep"] = maxf(c["deep"], sunk)
			_say(game, kind, "ground", "%.2f m at point %d, %s" % [sunk, part, st], n)
		for k in sp.size() - 1 if st != "buried" else 0:          # (a lizardfish in the sand belongs there)
			for layer: int in [1, WorldDecor.LIVING]:
				_ray.collision_mask = layer
				_ray.from = sp[k]
				_ray.to = sp[k + 1]
				var hit := space.intersect_ray(_ray)
				if hit.is_empty():             # (a convex shape is not seen from within)
					_ray.from = sp[k + 1]
					_ray.to = sp[k]
					hit = space.intersect_ray(_ray)
				if not hit.is_empty() and not (hit["collider"] as Node).get_parent() is Terrain:
					var what := "rock" if layer == 1 else "coral"
					c[what] += 1
					_say(game, kind, what, "%s, %s at %s" % [st, (hit["collider"] as Node).name, hit["position"]], n)
		for j in all.size():
			if j != i and all[j].global_position.distance_to(n.global_position) < 2.5 + 0.5 * (sp[0].distance_to(sp[-1]) + spines[j][0].distance_to(spines[j][-1])):
				var near := 9.0
				for a in sp.size() - 1:
					for b in spines[j].size() - 1:
						var g := Geometry3D.get_closest_points_between_segments(sp[a], sp[a + 1], spines[j][b], spines[j][b + 1])
						near = minf(near, g[0].distance_to(g[1]))
				if near < (thick + float(all[j].call("girth"))) * 0.7 and not _cleans(n, sp, all[j]) and not _cleans(all[j], spines[j], n):
					c["other"] += 1
					_say(game, kind, "other", "%s with %s (%s), %.2f m" % [st, all[j].call("kind_name"), all[j].call("doing"), near], n)
				elif all[j].has_method("fins"):          # (a whale shark: its pectorals are as long as a diver)
					var fins: PackedVector3Array = all[j].call("fins")
					for f in range(0, fins.size(), 2):
						for a in sp.size() - 1:
							var g := Geometry3D.get_closest_points_between_segments(sp[a], sp[a + 1], fins[f], fins[f + 1])
							if g[0].distance_to(g[1]) < 0.7 * thick:
								c["other"] += 1
								_say(game, kind, "other", "%s with fin %d of %s, %.2f m" % [st, f / 2, all[j].call("kind_name"), g[0].distance_to(g[1])], n)
								break
		var body := 9.0
		for a in sp.size() - 1:
			var g := Geometry3D.get_closest_points_between_segments(sp[a], sp[a + 1], diver + Vector3.DOWN * 0.45, diver + Vector3.UP * 0.45)
			body = minf(body, g[0].distance_to(g[1]))
		if body < 0.28 + thick * 0.7:
			c["diver"] += 1
			_say(game, kind, "diver", "%s, %.2f m" % [st, body], n)
		var id := n.get_instance_id()
		# (some way off they move every second frame, or fourth)
		var was: Array = _last.get_or_add(id, [sp[0], _now])
		var gone := (was[0] as Vector3).distance_to(sp[0])
		var fast: float = 1.3 * (n.get("vel") as Vector3).length() if n.get("vel") is Vector3 else 0.0
		var pl: Player = game.get("player")
		if gone > maxf(maxf(11.0 if st in ["bolt", "strike", "leap"] else 7.0, fast) * (_now - float(was[1])), 0.12) \
				and not (gone > 2.0 and SeaCreature._unseen(pl, was[0]) and SeaCreature._unseen(pl, sp[0])):      # (one that lies down while nobody looks is there at once)
			c["jump"] += 1
			_say(game, kind, "jump", "%.2f m, %s" % [gone, st], n)
		if gone > 0.0001 or _now - float(was[1]) > 0.3:
			_last[id] = [sp[0], _now]


## One that cleans another touches its skin; only being in its flesh counts.
func _cleans(fish: Node3D, sp: PackedVector3Array, host: Node3D) -> bool:
	if fish.get("_cleaned") != host:
		return false
	var big := host as SeaCreature
	for k in (sp.size() - 1) * 4 + 1:
		var a := mini(k / 4, sp.size() - 2)
		if big.way_out(sp[a].lerp(sp[a + 1], k / 4.0 - a)).length() > 0.03 + 0.012 * big.size:
			return false
	return true


func _say(game: Game, kind: String, what: String, text: String, n: Node3D) -> void:
	var key := kind + what
	_said[key] = int(_said.get(key, 0)) + 1
	if _log and int(_said[key]) in [1, 2, 3, 60, 300]:
		print("[Test] life: %s %s: %s at %s, frame %d, %s" % [kind, what, text, n.global_position.snapped(Vector3.ONE * 0.01), game.get("_frame"), n.name])


func report() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var space := tree.root.get_world_3d().direct_space_state
	var clear := 0
	for s: CaveShark in tree.get_nodes_in_group("cave_sharks"):
		var at := s.scrape(space)
		if at == Vector3.INF:
			clear += 1
		else:
			print("[Test] life: the way of a whitetip touches rock at ", at.snappedf(0.1))
	print("[Test] life: %d whitetips with a clear way, or none" % clear)
	for kind: String in _n:
		var c: Dictionary = _n[kind]
		var st := ""
		for s: String in c["states"]:
			st += " %s %.0f s" % [s, c["states"][s]]
		print("[Test] life: %-10s %6d steps, in the ground %d (%.2f m), in rock %d, in coral %d, in another %d, in the diver %d, jumps %d |%s" % [
			kind, c["steps"], c["ground"], c["deep"], c["rock"], c["coral"], c["other"], c["diver"], c["jump"], st])
