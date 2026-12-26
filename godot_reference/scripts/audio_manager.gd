extends Node
## Tiny pooled sound manager for all procedural WAV effects.

const POOL_SIZE := 20
var _players: Array[AudioStreamPlayer] = []
var _streams: Dictionary = {}
var _cursor := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for f in DirAccess.get_files_at("res://audio"):
		if f.ends_with(".wav"):
			var key := f.trim_suffix(".wav")
			_streams[key] = load("res://audio/" + f)
	for i in range(POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_players.append(p)

func play(sfx_name: String, volume: float = 1.0, pitch: float = 1.0) -> void:
	if not _streams.has(sfx_name) or _players.is_empty():
		return
	var p := _players[_cursor]
	_cursor = (_cursor + 1) % _players.size()
	p.stream = _streams[sfx_name]
	p.volume_db = linear_to_db(clampf(volume, 0.001, 1.0))
	p.pitch_scale = clampf(pitch, 0.5, 2.0)
	p.play()

func play_at(sfx_name: String, world_pos: Vector3, listener_pos: Vector3, base_volume: float = 1.0) -> void:
	var d := world_pos.distance_to(listener_pos)
	var vol := base_volume * clampf(1.0 - d / 42.0, 0.0, 1.0)
	if vol > 0.02:
		play(sfx_name, vol, randf_range(0.95, 1.05))
