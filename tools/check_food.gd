extends SceneTree
## Is there something to eat wherever the diver goes? (headless):
##   godot --headless --path . -s tools/check_food.gd [-- --zone=start|site|coasts|slopes|deep] [--blocks=8] [--list] [--at=x,z]
## Fills blocks of 3 x 3 chunks as the game does and measures, from points of the seabed of
## the middle one, how far the nearest food is (SeaFood); prints what there is per chunk and
## what is badly placed: buried, in the air, or with no water in front of it. Every zone at
## once takes about a minute. Exits with code 1 when a median is over 25 m where a diver
## without a base can live (start, site, coasts).

const ZONES := {
	#          metres from the start, depth, blocks of 3 x 3 chunks
	"start": [0.0, 60.0, 1.8, 45.0, 4], "site": [60.0, 260.0, 1.8, 45.0, 8], "coasts": [260.0, 3000.0, 1.8, 35.0, 12],
	"slopes": [260.0, 3000.0, 35.0, 70.0, 6], "deep": [260.0, 3000.0, 70.0, 100.0, 5],
}


var _here := Vector2.INF


func _init() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var bad := 0
	WorldDecor._chunk_meshes()       # loads the terrain and the models
	if args.has("at"):       # only the chunks round that point
		var at := String(args["at"]).split_floats(",")
		_here = Vector2(at[0], at[1])
		bad += _zone("slopes", 1, args.has("list"))
		quit(1 if bad > 0 else 0)
		return
	for zone: String in ZONES:
		if args.get("zone", zone) == zone:
			bad += _zone(zone, int(args.get("blocks", str(ZONES[zone][4]))), args.has("list"))
	quit(1 if bad > 0 else 0)


func _zone(zone: String, blocks: int, list: bool) -> int:
	var z: Array = ZONES[zone]
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var found: Array[float] = []
	var kinds := {}
	var chunks := 0
	var faults := 0
	var t0 := Time.get_ticks_msec()
	var used := {}
	for _b in blocks:
		var key := Vector2i.ZERO
		for _try in 6000:
			var p := Vector2.from_angle(rng.randf() * TAU) * (sqrt(rng.randf()) * (float(z[1]) - float(z[0])) + float(z[0]) if zone != "site" else rng.randf_range(z[0], z[1]))
			var h := Terrain.height_at(p.x, p.y)
			key = Vector2i((p / Terrain.CHUNK).floor())
			if h < -float(z[2]) and h > -float(z[3]) and not used.has(key):
				break
		if _here != Vector2.INF:
			key = Vector2i((_here / Terrain.CHUNK).floor())
			z = [0.0, 0.0, 1.8, 105.0]
		used[key] = true
		var foods: Array[Vector3] = []
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var root := Node3D.new()
				WorldDecor.populate_chunk(root, key + Vector2i(dx, dz), Terrain.CHUNK)
				chunks += 1
				for n in root.get_children():
					if n is SeaFood:
						var at: Transform3D = (n as SeaFood).what["at"]
						foods.append(at.origin)
						kinds[n.kind] = int(kinds.get(n.kind, 0)) + 1
						var why := _fault(n as SeaFood)
						if why != "":
							faults += 1
							print("  %s at %s: %s" % [n.kind, at.origin.snappedf(0.01), why])
						elif list:
							print("  %s at --pos=%.2f,%.2f,%.2f" % [n.kind, at.origin.x, at.origin.y, at.origin.z])
				root.free()
		for _i in 80:
			var q := (Vector2(key) + Vector2(rng.randf(), rng.randf())) * Terrain.CHUNK
			var h := Terrain.height_at(q.x, q.y)
			if h > -float(z[2]) or h < -float(z[3]):
				continue
			var best := INF
			for f in foods:
				best = minf(best, f.distance_to(Vector3(q.x, h + 1.0, q.y)))
			found.append(minf(best, 130.0))
	if found.is_empty():
		print("no seabed a diver can reach there")
		return 0
	found.sort()
	var what: PackedStringArray = []
	for k: String in kinds:
		what.append("%s %.1f" % [k, float(kinds[k]) / chunks])
	var mid := found[found.size() / 2]
	print("%-7s nearest food: median %.0f m, 90%% within %.0f m, farthest %.0f m (%d points, %d chunks). A chunk has %s. %d badly placed. %.1f s" % [
			zone, mid, found[int(found.size() * 0.9)], found[-1], found.size(), chunks, ", ".join(what), faults, (Time.get_ticks_msec() - t0) / 1000.0])
	return int(mid > 25.0 and zone in ["start", "site", "coasts"]) + int(faults > 0)


## What is wrong with the place of one, "" when nothing is.
func _fault(n: SeaFood) -> String:
	for at: Transform3D in [n.what["at"], n.what.get("roam", n.what["at"])]:
		var up := at.basis.y.normalized()
		var p := at.origin
		if Seabed.solid(p + up * 0.10):
			return "buried"
		if Seabed.first_hit(p + up * 0.30, p - up * (0.15 + float(n.what.get("stone", 0.0)))) < 0.0:
			return "in the air"
		if not SeaFood.within_reach(at):
			return "no way to reach it"
	return ""
