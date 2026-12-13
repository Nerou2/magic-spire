extends AudioStreamPlayer

const Profile=preload("res://data/girl_sound_profile.gd")
var rng=RandomNumberGenerator.new()
var last_cue=""
var last_path=""
var enabled=true
var volume=1.0

func _ready() -> void:
 name="HeroVoice"
 max_polyphony=1
 rng.randomize()

# Same shape as interaction_audio.gd::configure: off or zero stops the clip at once and drops later cues.
func configure(active: bool, level: float) -> void:
 enabled=active;volume=clampf(level,0.0,1.0)
 volume_db=linear_to_db(maxf(volume,0.0001))
 if not enabled or volume==0: stop()

func consume(cues: Array) -> void:
 if not enabled or volume==0 or playing or stream_paused: return
 var selected_cue=Profile.select_cue(cues)
 if selected_cue=="": return
 var pool=Profile.pool(selected_cue)
 if pool.is_empty(): return
 var selected_path=pool[rng.randi_range(0,pool.size()-1)]
 if not ResourceLoader.exists(selected_path): return
 var selected=load(selected_path)
 if not selected is AudioStreamOggVorbis: return
 selected.loop=false
 stream=selected
 last_cue=selected_cue
 last_path=selected_path
 play()
