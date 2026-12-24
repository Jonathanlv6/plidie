class_name AudioConfig
extends Resource
## All audio levels and mappings. Edit audio/audio_config.tres, not this script.

@export_group("Buses")
@export var bus_db := {}               ## Base level of each bus, in dB.
@export var limiter_ceiling_db := -2.0  ## Sample peak. True peaks can land about 0.6 dB higher.
@export_range(0.0, 1.0) var pan_width := 0.7
@export var board_width := 20.0        ## Board units across, used to pan from x.

@export_group("Impacts")
@export var impulse_min := 0.3         ## N*s. At or below this a hit is as quiet as it gets.
@export var impulse_max := 14.0
@export var quiet_db := -20.0          ## Level at impulse_min, relative to a full hit.
@export var strength_steps := PackedFloat32Array()  ## Impulses where medium and hard begin.
@export var strength_loudness := {}    ## Built-in loudness of each recorded strength, in dB.
@export var body_pitch_random := 0.04  ## Orb body only. Surfaces and chimes are never repitched.
@export var body_db := 0.0
@export var surface_db := 0.0
@export var body_voices := 14
@export var surface_voices := 14
@export var retrigger_ms := 45         ## The same orb and peg cannot sound again sooner than this.
@export var bodies := {}               ## Game material -> sound material.
@export var surfaces := {}             ## Event surface -> surface sound.

@export_group("Chimes")
@export var chime_elements := PackedStringArray()   ## Element types that climb the scale.
@export var hazard_elements := PackedStringArray()  ## Element types that play the tritone clunk.
@export var chime_count := 14          ## Later hits hold the top note.
@export var chime_voices := 10
@export var chime_overflow_db := -8.0  ## Body level when every chime voice is busy.
@export var milestones := {}           ## Hit count -> sound.

@export_group("Events")
@export var sounds := {}               ## Name -> {file, n (variants), bus, db, loop}.
@export var game_events := {}          ## Simulation event type -> sound.
@export var calm := {}                 ## Sound -> its calm replacement.
@export var sequences := {}            ## Name -> [[seconds, sound], ...]. {tier} is filled in.
@export var after_bank := PackedStringArray()       ## Result sounds that wait for a cash-in to finish.
@export var payout_tiers := PackedInt32Array()      ## Payouts where tiers 2, 3 and 4 begin.
@export var coin_rattle_tier := 3

@export_group("Furnace")
@export var fuse_levels := {}          ## Fuse state -> {heat, draft, klaxon (dings a second), enter (sound)}.

@export_group("Music")
@export var stem_db := {}
@export var stem_fade := 0.6
@export var track_fade := 1.8

@export_group("Slow motion")
@export var slowmo_lowpass_hz := 650.0
@export var slowmo_duck_db := {}       ## Bus -> dB while slow motion is on.
@export var slowmo_fade := 0.06
@export var slowmo_max_s := 1.1        ## Real seconds.
@export var slowmo_sounds := PackedStringArray()
