extends RefCounted
const Audio=preload("res://ui/interaction_audio.gd")
const Settings=preload("res://ui/display_settings.gd")
const Queries=preload("res://ui/target_queries.gd")
const CardInput=preload("res://tests/card_interaction_ui_cases.gd")
const Touch=preload("res://tests/touch_ui_cases.gd")
const Pointer=preload("res://tests/target_sidebar_ui_cases.gd")

static func run(t) -> void:
 var ui=t.ui;var audio=ui.interaction_audio;var heard=[]
 var listener=func(cue):heard.append(cue)
 audio.played.connect(listener)
 audio.configure(true,0.7)
 t.check(Audio.CLIPS.size()==17 and Audio.CLIPS.values().all(func(clip):return clip is AudioStreamWAV and clip.loop_mode==AudioStreamWAV.LOOP_DISABLED and clip.get_length()>0 and clip.get_length()<1.3),"SFX all 17 approved clips import as finite non-looping audio")
 audio.stop_all();heard.clear()
 await t.open_menu()
 t.check(heard==["window_open"],"SFX native menu open replaces its generic button click")
 heard.clear();ui.render(ui.view);await t.frames()
 t.check(heard.is_empty(),"SFX rebuilding an open window never replays its sound")
 await t.close_information()
 t.check(heard==["window_close"],"SFX native close emits only the quiet closing clip")
 t.check(audio.voices.control.stream==Audio.CLIPS.window_close,"SFX window close uses the quieter approved asset")

 var uid=await CardInput.setup(t,"strain")
 audio.stop_all();heard.clear();var before=ui.game.export_snapshot()
 await t.flip(uid)
 t.check(heard==["card_flip"] and ui.game.export_snapshot()==before,"SFX desktop flip sounds once without changing gameplay")
 audio.stop_all();heard.clear();ui.display_settings.reduced_card_motion=true
 var point=t.card_point(uid)
 await Touch.finger(t,point,true);await Touch.move(t,point+Vector2(0,70));await Touch.finger(t,point+Vector2(0,70),false)
 t.check(heard==["card_flip"] and ui.game.export_snapshot()==before,"SFX touch downward flip survives reduced animation mode without a click")
 ui.display_settings.reduced_card_motion=false
 audio.stop_all();heard.clear();await CardInput.start(t,uid)
 t.check(heard==["card_pickup"],"SFX real native card drag plays pickup once")
 await t.move_mouse(Vector2(10,10),true);await t.mouse_button(Vector2(10,10),MOUSE_BUTTON_LEFT,false)
 t.check(heard.has("cancel") and ui.game.export_snapshot()==before,"SFX invalid drop gives cancellation without playing a card")

 uid=await CardInput.setup(t,"panic")
 audio.stop_all();heard.clear();await CardInput.start(t,uid)
 var destination=Vector2(820,340)
 await t.move_mouse(destination,true);await t.mouse_button(destination,MOUSE_BUTTON_LEFT,false)
 t.check(heard.has("card_play") and heard.has("card_exhaust") and not heard.has("cancel"),"SFX accepted self-card drop plays and exhausts without cancellation")

 ui.restart(42);await t.frames();audio.stop_all();heard.clear()
 t.check(await t.click("attack",{"type":"fireball","enemy":ui.selected_enemy}),"SFX real fireball action commits")
 t.check(heard==["fireball"],"SFX fireball replaces generic success, impact and button sounds")
 t.check(audio.voices.action.stream==Audio.CLIPS.fireball,"SFX committed fireball starts its actual imported stream")
 heard.clear();ui.render(ui.view);await t.frames()
 t.check(heard.is_empty(),"SFX redraw never repeats the last fireball")
 audio.stop_all();heard.clear()
 var fire=Queries.find(ui.view,"attack",{"type":"fireball","enemy":ui.selected_enemy})
 before=ui.game.export_snapshot()
 ui.command_router.emit("attack",fire,ui.view.version+99);await t.frames()
 t.check(heard==["cancel"] and ui.game.export_snapshot()==before,"SFX stale command rejects without success audio or state changes")

 ui.restart(42);ui.game.state.pressure=75
 var rng=ui.game.state.rng.magic
 while ui.game._random_index("magic",ui.game.B.CAST_ROLL_STEPS)<ui.game.cast_view(ui.game.Cards.cast_profile(ui.game,"fireball")).winning_rolls: rng=ui.game.state.rng.magic
 ui.game.state.rng.magic=rng;ui.render();await t.frames();audio.stop_all();heard.clear()
 t.check(await t.click("attack",{"type":"fireball","enemy":ui.selected_enemy}),"SFX payable failed cast commits through real input")
 t.check(heard==["spell_failure"] and ui.game._magic_failed,"SFX failed fireball emits only failure rather than its explosion")

 audio.stop_all();heard.clear()
 for i in range(20): audio.request("button");audio.request("card_draw")
 await t.frames()
 t.check(heard.count("button")==1 and heard.count("card_draw")==1,"SFX repeated cues coalesce within one presentation frame")
 audio.stop_all();heard.clear();audio.request("fireball");audio.configure(false,0.7);await t.frames()
 t.check(heard.is_empty() and audio.voices.values().all(func(player):return not player.playing),"SFX disabling clears pending and active sounds immediately")
 audio.configure(true,0);audio.request("fireball");await t.frames()
 t.check(heard.is_empty(),"SFX zero volume prevents pending playback")
 audio.configure(true,0.7);audio.request("fireball");ui._return_home();await t.frames()
 t.check(not audio.voices.action.playing,"SFX returning home clears the pending action sound")
 await settings(t)
 audio.played.disconnect(listener)

static func settings(t) -> void:
 var ui=t.ui;var audio=ui.interaction_audio
 ui._open_drawer("show_options");await t.frames()
 await Pointer.press(t,ui.find_child("SettingsTab_audio",true,false))
 var toggle=ui.find_child("InteractionAudioEnabled",true,false)
 var slider=ui.find_child("InteractionAudioVolume",true,false)
 t.check(toggle!=null and slider!=null,"SFX settings expose an effect switch and volume slider")
 if toggle==null or slider==null: return
 await Pointer.press(t,toggle)
 t.check(not audio.enabled and not ui.display_settings.interaction_audio_enabled,"SFX native settings toggle controls playback")
 slider.value=37
 t.check(is_equal_approx(audio.volume,0.37) and is_equal_approx(ui.display_settings.interaction_audio_volume,0.37),"SFX settings volume updates the runtime player")
 var path="res://build/sfx-settings-%s.cfg" % Time.get_ticks_usec()
 var saved=Settings.new();saved.path=path;saved.initialize(t.root)
 saved.set_interaction_audio(false,0.37)
 var loaded=Settings.new();loaded.path=path;loaded.initialize(t.root)
 t.check(not loaded.interaction_audio_enabled and is_equal_approx(loaded.interaction_audio_volume,0.37),"SFX effect preferences persist in an isolated settings file")
 DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
 ui.display_settings.set_interaction_audio(true,0.7);audio.configure(true,0.7)
 # Master controls: top of the sound page, written to the Master bus only by display_settings.gd::apply_master_bus.
 # The run may start muted (sandbox preset), so the bus state seen here is restored at the end of this block.
 var bus_mute=AudioServer.is_bus_mute(0);var bus_db=AudioServer.get_bus_volume_db(0)
 var master=ui.find_child("MasterMuted",true,false);var master_volume=ui.find_child("MasterVolume",true,false);var master_caption=ui.find_child("MasterVolumeLabel",true,false)
 t.check(master!=null and master_volume!=null and master_caption!=null and master.get_index()==0 and master.get_parent()==toggle.get_parent() and master.text=="全部静音" and master_caption.text=="主音量 · 100%" and not master.button_pressed and master_volume.value==100,"SFX master mute and volume open the sound page with their defaults")
 if master==null or master_volume==null or master_caption==null: return
 await Pointer.press(t,master)
 t.check(ui.display_settings.master_muted and AudioServer.is_bus_mute(0),"SFX real master switch press mutes the Master bus")
 await drag_slider(t,master_volume,40)
 var level=master_volume.value/100.0
 t.check(absf(master_volume.value-40)<=3 and is_equal_approx(ui.display_settings.master_volume,level) and is_equal_approx(AudioServer.get_bus_volume_db(0),linear_to_db(level)) and master_caption.text=="主音量 · %d%%" % roundi(master_volume.value) and AudioServer.is_bus_mute(0),"SFX real master slider drag sets the Master bus volume and caption while staying muted")
 ui.display_settings.set_master_audio(false,0.0)
 var cleared=not AudioServer.is_bus_mute(0) and AudioServer.get_bus_volume_db(0)<=linear_to_db(0.0001)+0.01
 ui.display_settings.set_master_audio(bus_mute,db_to_linear(bus_db))
 t.check(cleared and AudioServer.is_bus_mute(0)==bus_mute and is_equal_approx(AudioServer.get_bus_volume_db(0),bus_db),"SFX master unmute and zero volume reach the bus and the run's starting bus state is restored")
 var reset=Settings.new();reset.path="res://build/master-reset-%d.cfg" % Time.get_ticks_usec()
 reset.master_muted=not bus_mute;reset.master_volume=0.3;reset.initialize(t.root,false)
 t.check(not reset.master_muted and reset.master_volume==1.0 and AudioServer.is_bus_mute(0)==bus_mute and is_equal_approx(AudioServer.get_bus_volume_db(0),bus_db),"SFX initialize resets master fields without writing the Master bus")
 var writers=[];var callers=[]
 for file in ui_sources("res://ui"):
  var owner=""
  for line in FileAccess.get_file_as_string(file).split("\n"):
   if line.begins_with("func "): owner=line.get_slice("(",0).trim_prefix("func ")
   if line.strip_edges().begins_with("#"): continue
   if "AudioServer.set_bus_" in line: writers.append(file.get_file()+"::"+owner)
   elif "apply_master_bus(" in line and not line.begins_with("func "): callers.append(file.get_file()+"::"+owner)
 t.check(writers==["display_settings.gd::apply_master_bus","display_settings.gd::apply_master_bus"] and callers==["display_settings.gd::set_master_audio","main.gd::_ready"],"SFX one function writes the Master bus, called at startup and on player change only: writers="+str(writers)+" callers="+str(callers))
 channel_persists(t,"master_muted",false,"master_volume",1.0)
 ui.display_settings.master_muted=false;ui.display_settings.master_volume=1.0
 if t.screenshots.any(func(name):return String(name).begins_with("ui-audio-")): await sound_page_shots(t,bus_mute,bus_db)
 ui._close_drawers();ui._refresh_drawers();await t.frames()

# Review screenshots of the sound page (written only when named): default state at three viewports, then the
# master mute on at 1920x1080. The bus and fields return to the run's starting state afterwards.
static func sound_page_shots(t, bus_mute: bool, bus_db: float) -> void:
 var ui=t.ui;var old_size=t.root.size
 for size in [Vector2i(1280,720),Vector2i(1920,1080),Vector2i(2400,1080)]:
  t.root.size=size;ui._close_drawers();ui._open_drawer("show_options");ui.options_tab="audio";ui._refresh_drawers();await t.frames(8)
  await t.capture("ui-audio-%dx%d.png" % [size.x,size.y])
  # Bottom of the page through the scroll bar: the last two rows must be inside the visible area.
  var scroll=ui.find_child("AudioOptionsScroll",true,false)
  var bar=scroll.get_v_scroll_bar();bar.value=bar.max_value-bar.page;await t.frames(8)
  var view=scroll.get_global_rect()
  var rows=["EquipmentSoundEnabled","HeroVoiceEnabled"].map(func(name):return ui.find_child(name,true,false))
  t.check(rows.all(func(n):return n!=null and view.encloses(n.get_global_rect())),"SFX sound page scrolled to the bottom shows the equipment sound and hero voice switches at %dx%d" % [size.x,size.y])
  await t.capture("ui-audio-%dx%d-bottom.png" % [size.x,size.y])
 t.root.size=Vector2i(1920,1080)
 ui.display_settings.set_master_audio(true,1.0);ui._refresh_drawers();await t.frames(8)
 await t.capture("ui-audio-1920x1080-muted.png")
 ui.display_settings.set_master_audio(bus_mute,db_to_linear(bus_db))
 ui.display_settings.master_muted=false;ui.display_settings.master_volume=1.0
 t.root.size=old_size;await t.frames(8)

# Every .gd file below a directory, sorted, for source-shape checks.
static func ui_sources(directory: String) -> Array:
 var files=[]
 for name in DirAccess.get_files_at(directory):
  if name.ends_with(".gd"): files.append(directory.path_join(name))
 for name in DirAccess.get_directories_at(directory): files.append_array(ui_sources(directory.path_join(name)))
 files.sort()
 return files

# The sound page scrolls: bring the row into view before real input reaches it.
static func reveal(t, control: Control) -> void:
 var node=control.get_parent()
 while node!=null and not node is ScrollContainer: node=node.get_parent()
 if node!=null:
  node.ensure_control_visible(control);await t.frames()

# Real pointer drag of a settings slider from its current grabber position to the given percent.
static func drag_slider(t, slider: HSlider, percent: float) -> void:
 await reveal(t,slider)
 var rect=slider.get_global_rect();var grab=float(slider.get_theme_icon("grabber").get_width())
 var at=func(value):return Vector2(rect.position.x+grab*0.5+(rect.size.x-grab)*value/100.0,rect.get_center().y)
 var from=at.call(slider.value);var to=at.call(percent)
 await t.move_mouse(from);await t.mouse_button(from,MOUSE_BUTTON_LEFT,true)
 await t.move_mouse(to,true);await t.mouse_button(to,MOUSE_BUTTON_LEFT,false)
 await t.frames()

# One sound channel row on the sound page: real switch presses and slider drag reach the player and settings.
# Leaves the channel at its defaults.
static func channel_row(t, prefix: String, key: String, player, enabled_text: String, volume_text: String) -> void:
 var ui=t.ui;var fallback=Settings.new()
 ui._open_drawer("show_options");await t.frames()
 await Pointer.press(t,ui.find_child("SettingsTab_audio",true,false))
 var toggle=ui.find_child(prefix+"Enabled",true,false);var slider=ui.find_child(prefix+"Volume",true,false);var caption=ui.find_child(prefix+"VolumeLabel",true,false)
 var default_volume=float(fallback.get(key+"_volume"))
 t.check(toggle!=null and slider!=null and caption!=null and toggle.text==enabled_text and toggle.button_pressed and caption.text==volume_text.format({"percent":roundi(default_volume*100)}),"AUDIO "+key+" row offers its switch, caption and slider on the sound page")
 if toggle==null or slider==null or caption==null: return
 await reveal(t,toggle);await Pointer.press(t,toggle)
 t.check(not player.enabled and not ui.display_settings.get(key+"_enabled"),"AUDIO "+key+" real switch press turns the channel off")
 await Pointer.press(t,toggle)
 t.check(player.enabled and ui.display_settings.get(key+"_enabled"),"AUDIO "+key+" second switch press turns the channel back on")
 await drag_slider(t,slider,60)
 var level=slider.value/100.0
 t.check(absf(slider.value-60)<=3 and is_equal_approx(player.volume,level) and is_equal_approx(ui.display_settings.get(key+"_volume"),level) and is_equal_approx(player.volume_db,linear_to_db(level)) and caption.text==volume_text.format({"percent":roundi(slider.value)}),"AUDIO "+key+" real slider drag updates player, setting and caption")
 ui.display_settings.call("set_"+key,true,default_volume);player.configure(true,default_volume)
 ui._close_drawers();ui._refresh_drawers();await t.frames()

# One switch and volume pair in display-settings.cfg [audio]: missing keys keep defaults, malformed values read
# back as defaults, volume clamps to [0,1], and save() then a fresh read keeps a changed pair.
static func channel_persists(t, flag: String, flag_default: bool, volume: String, volume_default: float) -> void:
 var root="res://build/audio-settings-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]
 DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(root))
 var rows=[
  ["missing keys",{},flag_default,volume_default],
  ["legal values",{flag:not flag_default,volume:0.45},not flag_default,0.45],
  ["volume above range",{volume:1.7},flag_default,1.0],
  ["volume below range",{volume:-0.5},flag_default,0.0],
  ["volume at zero",{volume:0},flag_default,0.0],
  ["malformed values",{flag:"no",volume:"loud"},flag_default,volume_default],
  ["non-boolean and non-finite",{flag:1,volume:INF},flag_default,volume_default],
  ["not a number",{flag:[],volume:NAN},flag_default,volume_default],
 ]
 var failed=[]
 for index in range(rows.size()):
  var source=root.path_join("source-%d.cfg" % index);var config=ConfigFile.new()
  config.set_value("unrelated","key",1)
  for key in rows[index][1]: config.set_value("audio",key,rows[index][1][key])
  config.save(source)
  var reader=Settings.new();reader.path=root.path_join("read-%d.cfg" % index)
  if not reader.import_from(source) or reader.get(flag)!=rows[index][2] or not is_equal_approx(float(reader.get(volume)),rows[index][3]): failed.append(rows[index][0])
 var writer=Settings.new();writer.path=root.path_join("saved.cfg")
 writer.set(flag,not flag_default);writer.set(volume,0.25);writer.save()
 var back=Settings.new();back.path=root.path_join("back.cfg")
 if not back.import_from(writer.path) or back.get(flag)!=(not flag_default) or not is_equal_approx(float(back.get(volume)),0.25): failed.append("save then read")
 t.check(failed.is_empty() and Settings.new().get(flag)==flag_default and Settings.new().get(volume)==volume_default,"AUDIO settings "+flag+"/"+volume+" default, read, clamp and round-trip: failed="+str(failed))
