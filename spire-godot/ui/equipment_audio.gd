extends AudioStreamPlayer

# Each committed operation may overlap an earlier tail; no delayed audio queue.
signal played
var enabled=true
var volume=1.0
const CUE="rope_leather_tension"
const CLIP=preload("res://assets/audio/rope-leather-tension.mp3")

func _ready() -> void:
 name="EquipmentAudio"
 stream=CLIP
 max_polyphony=8

# Same shape as interaction_audio.gd::configure: off or zero stops the tails at once and drops later cues.
func configure(active: bool, level: float) -> void:
 enabled=active;volume=clampf(level,0.0,1.0)
 volume_db=linear_to_db(maxf(volume,0.0001))
 if not enabled or volume==0: stop()

func consume(cues: Array) -> void:
 if not enabled or volume==0 or CUE not in cues or stream_paused: return
 play()
 played.emit()
