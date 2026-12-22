extends Node
## Test pilot (main.gd --dive=...): swims the diver through a submarine cave with the same
## keys and turns a player has, from over its opening to a place inside and back out:
##   --site=cave_gruta[,N] --dive=far    the corner farthest from the exit, and back
##   --site=cave_gruta[,N] --dive=all    the end of every gallery and every room, one by one
##   --site=cave_gruta[,N] --dive=sharks    wakes each of its sharks and follows it out,
##                                          round and back to its bed, or says where it met rock
## --part=0/3 does a third of them. With --fixed-fps 30 and --headless it runs many times
## faster than real time. Prints the air and the time spent at each place and where the
## diver got stuck, if it did.
## With --mortal it can run out of air; otherwise it only counts how much it spends.

const TURN := 2.6            # rad/s it turns the view, as with a mouse
const NEAR := 1.2            # metres from a point at which it heads for the next one

var game: Game
var _site: Dictionary
var _goals: Array[int] = []
var _path: Array = []
var _k := 0
var _back := false
var _t := 0.0
var _t0 := 0.0
var _still := 0.0
var _best := INF
var _stuck := 0
var _done := false
var _air := 0.0
var _spent := 0.0            # air used since it set out


func _ready() -> void:
	game = Game.instance
	process_physics_priority = -10


func _physics_process(delta: float) -> void:
	_t += delta
	var pl := game.player
	if _done or _t < 1.0:
		return
	if _site.is_empty():
		_site = Caves.near(pl.camera.global_position, 40.0)
		if _site.is_empty():
			return
	if _site["state"] != Caves.HERE or CaveLife.busy(_site["root"]):
		return
	if game.args["dive"] == "sharks":
		_watch_sharks()
		return
	if _path.is_empty():
		if _goals.is_empty() and not has_meta("chosen"):
			set_meta("chosen", true)
			_choose()
		if _goals.is_empty():
			_finish()
			return
		_set_out(_goals.pop_front())
	if not game.args.has("mortal"):
		_spent += maxf(_air - pl.oxygen, 0.0)
		pl.oxygen = pl.max_oxygen()
		pl.health = 100.0
		_air = pl.oxygen
	var eye := pl.camera.global_position
	var to: Vector3 = _path[_k] - eye
	if to.length() < NEAR:
		_k += 1
		_best = INF
		_still = 0.0
		if _k >= _path.size():
			_arrive()
			return
		to = _path[_k] - eye
	# getting nowhere?
	if to.length() < _best - 0.15:
		_best = to.length()
		_still = 0.0
	else:
		_still += delta
		if _still > 4.0:
			_stuck += 1
			var here: Vector3 = (_site["inv"] as Transform3D) * eye
			print("[Dive] STUCK at %s heading for %s, %s" % [here.snappedf(0.1), ((_site["inv"] as Transform3D) * (_path[_k] as Vector3)).snappedf(0.1), "on the way out" if _back else "on the way in"])
			pl.global_position += to          # and on from the next point
			_still = 0.0
			_best = INF
	var yaw := atan2(-to.x, -to.z)
	var pitch := asin(clampf(to.normalized().y, -0.99, 0.99))
	var dy := wrapf(yaw - pl.rotation.y, -PI, PI)
	var dp := pitch - pl._pitch
	pl.set_look(pl.rotation.y + clampf(dy, -TURN * delta, TURN * delta), pl._pitch + clampf(dp, -TURN * delta, TURN * delta))
	if absf(dy) < 1.0:
		Input.action_press("move_forward")
	else:
		Input.action_release("move_forward")


func _choose() -> void:
	var d := Caves.info(_site["id"])
	var end := {}                 # gallery -> its two ends, room -> its middle
	for i in (d["way"] as Array).size():
		var w: Array = d["way"][i]
		var r := int(w[5])
		if not end.has(r) or float(w[6]) > float(d["way"][end[r]][6]):
			end[r] = i
	var all: Array = end.values()
	all.sort_custom(func(a: int, b: int) -> bool: return d["way_out"][a] > d["way_out"][b])
	if game.args["dive"] == "far":
		all = [all[0]]
	var part: PackedStringArray = (game.args.get("part", "0/1") as String).split("/")
	for k in all.size():
		if k % int(part[1]) == int(part[0]):
			_goals.append(all[k])
	print("[Dive] %s: %d places to go to" % [_site["name"], _goals.size()])


func _set_out(goal: int) -> void:
	var d := Caves.info(_site["id"])
	var xf: Transform3D = _site["xf"]
	var job := {"xf": xf, "space": game.get_world_3d().direct_space_state}
	var at: PackedVector3Array = d["way_at"]
	var way := CaveLife._bent(job, Caves.route(d, at[goal])["way"])
	if way.is_empty():
		print("[Dive] no way to %s" % at[goal])
		_stuck += 1
		return
	way.reverse()
	_path = way.map(func(p: Vector3) -> Vector3: return xf * p)
	_k = 0
	_back = false
	_best = INF
	_still = 0.0
	set_meta("goal", goal)
	var pl := game.player
	pl.global_position = _path[0] + Vector3.UP * 1.5
	pl.velocity = Vector3.ZERO
	_air = pl.oxygen
	_spent = 0.0
	_t0 = _t


func _arrive() -> void:
	var pl := game.player
	var d := Caves.info(_site["id"])
	var w: Array = d["way"][get_meta("goal")]
	if not _back:
		set_meta("in", [_t - _t0, _spent])
		_back = true
		_path.reverse()
		_k = 1
		return
	var i: Array = get_meta("in")
	print("[Dive] %s (%s), %.0f m in: %.0f s and %.0f of air to get there; %.0f s and %.0f of air in all" % [Vector3(w[0], w[1], w[2]), "room" if int(w[5]) < 0 else "gallery", w[6], i[0], i[1], _t - _t0, _spent])
	_path = []


func _finish() -> void:
	_done = true
	Input.action_release("move_forward")
	print("[Dive] done, stuck %d times" % _stuck)
	if DisplayServer.get_name() == "headless":
		get_tree().quit(1 if _stuck > 0 else 0)


# ---------------------------------------------------------------- the sharks

var _sharks: Array = []
var _shark: CaveShark
var _leg := -1
var _since := 0.0
var _scrapes := 0


func _watch_sharks() -> void:
	var pl := game.player
	if not has_meta("sharks"):
		set_meta("sharks", true)
		_sharks = (_site["root"] as Node).get_children().filter(func(n: Node) -> bool: return n is CaveShark)
		print("[Dive] %s: %d sharks" % [_site["name"], _sharks.size()])
	pl.oxygen = pl.max_oxygen()
	pl.health = 100.0
	if _shark == null:
		if _sharks.is_empty():
			print("[Dive] sharks done, %d scrapes" % _scrapes)
			_done = true
			if DisplayServer.get_name() == "headless":
				get_tree().quit(1 if _scrapes > 0 else 0)
			return
		_shark = _sharks.pop_front()
		_leg = -1
		_t0 = _t
		_since = _t
	# beside its bed until it sets out, and then out of its way
	var bed: Vector3 = _shark._bed.origin
	var far := bed + Vector3.UP * 0.9 if _shark._leg == 0 and _leg <= 0 else _shark.position + Vector3.UP * 30.0
	pl.global_position = far
	pl.velocity = Vector3.ZERO
	if _shark._leg != _leg:
		if _leg >= 0:
			print("[Dive]   %s: %.0f s, now at %s" % [["lying", "out", "round", "home"][_leg], _t - _since, ((_site["inv"] as Transform3D) * _shark.position).snappedf(0.1)])
		if _leg == 3 or (_leg == 2 and _shark._leg == 0):
			_shark = null
			return
		_leg = _shark._leg
		_since = _t
	if _t - _t0 > 400.0:
		print("[Dive]   it never went back to bed (leg %d)" % _leg)
		_scrapes += 1
		_shark = null
		return
	if _leg > 0:
		var q := PhysicsShapeQueryParameters3D.new()
		var ball := SphereShape3D.new()
		ball.radius = 0.12
		q.shape = ball
		q.collision_mask = 1
		for z: float in [-0.7, 0.0, 0.7]:
			q.transform = Transform3D(Basis(), _shark.global_transform * Vector3(0.0, 0.05, z))
			if q.transform.origin.distance_to(bed) > 1.6 and not game.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
				_scrapes += 1
				if _scrapes < 8:
					print("[Dive]   its %s in the rock at %s, going %s" % ["nose" if z < 0.0 else ("tail" if z > 0.0 else "belly"), ((_site["inv"] as Transform3D) * q.transform.origin).snappedf(0.1), ["", "out", "round", "home"][_leg]])
				break
