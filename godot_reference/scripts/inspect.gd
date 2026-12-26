class_name CSInspect
## Weapon inspect animations. Key: [time, rotation in degrees (x, y, z), offset].

const ANIMS := {
	# knife: toss-spin, then show both sides of the blade
	"knife": [[0.35, Vector3(0, 0, 360), Vector3(-0.08, 0.09, 0)], [0.9, Vector3(-30, 50, 360), Vector3(-0.14, 0.05, 0.05)], [1.5, Vector3(-30, -40, 360), Vector3(-0.1, 0.05, 0.05)], [2.0, Vector3(0, 0, 360), Vector3.ZERO]],
	# usp: tilt to check the suppressor side, then the other side
	"usp": [[0.4, Vector3(10, 65, 15), Vector3(-0.12, 0.05, 0)], [1.3, Vector3(14, 75, 20), Vector3(-0.13, 0.06, 0)], [1.8, Vector3(5, -30, -50), Vector3(-0.08, 0.04, 0)], [2.5, Vector3.ZERO, Vector3.ZERO]],
	# glock: sideways flick and a quick double check
	"glock": [[0.3, Vector3(0, 10, 90), Vector3(-0.12, 0.07, 0)], [0.8, Vector3(0, 35, 90), Vector3(-0.12, 0.07, 0)], [1.1, Vector3(0, 35, -20), Vector3(-0.08, 0.05, 0)], [1.7, Vector3(20, 55, 0), Vector3(-0.1, 0.05, 0)], [2.2, Vector3.ZERO, Vector3.ZERO]],
	# deagle: full spin on the trigger finger, then admire
	"deagle": [[0.55, Vector3(720, 0, 0), Vector3(-0.05, 0.05, 0)], [1.0, Vector3(735, 60, 25), Vector3(-0.14, 0.07, 0)], [1.9, Vector3(725, 72, 10), Vector3(-0.14, 0.07, 0)], [2.5, Vector3(720, 0, 0), Vector3.ZERO]],
	# mp9: roll over like checking the magazine
	"mp9": [[0.45, Vector3(5, 20, -75), Vector3(-0.1, 0.07, 0)], [1.1, Vector3(25, 30, -80), Vector3(-0.1, 0.09, 0)], [1.7, Vector3(10, 55, 35), Vector3(-0.14, 0.04, 0)], [2.4, Vector3.ZERO, Vector3.ZERO]],
	# ak47: show the left side, roll to the magazine, slap back
	"ak47": [[0.5, Vector3(8, 55, 30), Vector3(-0.14, 0.05, -0.04)], [1.4, Vector3(12, 62, 38), Vector3(-0.15, 0.06, -0.04)], [2.1, Vector3(20, -15, -65), Vector3(-0.06, 0.08, -0.02)], [2.7, Vector3(20, -20, -70), Vector3(-0.06, 0.08, -0.02)], [3.2, Vector3.ZERO, Vector3.ZERO]],
	# m4: raise it upright, turn around the barrel
	"m4": [[0.5, Vector3(35, 25, 0), Vector3(-0.12, 0.03, 0)], [1.1, Vector3(35, 30, 80), Vector3(-0.12, 0.05, 0)], [1.9, Vector3(35, 30, -55), Vector3(-0.1, 0.05, 0)], [2.7, Vector3.ZERO, Vector3.ZERO]],
	# awp: slow and heavy, look along the scope
	"awp": [[0.8, Vector3(5, 45, 20), Vector3(-0.16, 0.04, -0.08)], [1.8, Vector3(10, 55, 45), Vector3(-0.17, 0.06, -0.08)], [2.7, Vector3(-12, 30, -30), Vector3(-0.1, 0.02, -0.05)], [3.6, Vector3.ZERO, Vector3.ZERO]],
}

## Returns false once the animation is over.
static func apply(vm: Node3D, id: String, t: float) -> bool:
	var keys: Array = ANIMS.get(id, [])
	var prev: Array = [0.0, Vector3.ZERO, Vector3.ZERO]
	for k in keys:
		if t < k[0]:
			var w := smoothstep(0.0, 1.0, (t - prev[0]) / (k[0] - prev[0]))
			var rot: Vector3 = prev[1].lerp(k[1], w) * PI / 180.0
			var off: Vector3 = prev[2].lerp(k[2], w)
			var pivot := Vector3(0, -0.04, 0.02)  # around the grip
			var turn := Transform3D(Basis.from_euler(rot), pivot + off) * Transform3D(Basis(), -pivot)
			vm.transform = vm.transform * turn
			return true
		prev = k
	return false
