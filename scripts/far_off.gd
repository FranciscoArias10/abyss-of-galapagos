class_name FarOff
extends RefCounted
## The animals too far away to be seen. There are about a thousand of them, and each needs a look
## only once a second or so (SeaCreature._pace, FishSchool): until then it sleeps in here, without
## a turn in every frame.

const STEP := 0.05           # seconds from one place of the queue to the next
const PLACES := 64

static var _queue: Array[Array] = []         # who wakes up at each step: [the animal, since when it sleeps]
static var _clock := 0.0


## A new game.
static func forget() -> void:
	_queue.clear()
	_clock = 0.0


## n gets no turn for so many seconds (3 at most); then it is told how long it slept (slept).
static func sleep(n: Node, seconds: float) -> void:
	if _queue.is_empty():
		for i in PLACES:
			_queue.append([])
	n.set_process(false)
	_queue[(int((_clock + minf(seconds, 3.0)) / STEP) + 1) % PLACES].append([n, _clock])


## Every frame (Game).
static func tick(delta: float) -> void:
	if _queue.is_empty():
		return
	var from := int(_clock / STEP) + 1
	_clock += delta
	for i in range(from, mini(int(_clock / STEP), from + PLACES - 1) + 1):
		var due := _queue[i % PLACES]
		for e in due:
			if is_instance_valid(e[0]):
				e[0].slept(_clock - float(e[1]))
				e[0].set_process(true)
		due.clear()
