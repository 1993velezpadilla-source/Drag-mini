extends RefCounted

# One editable silhouette, movement and arrangement per move. The renderer and
# Foley synthesizer read this score without touching the combat simulation.
enum Shape { BLADE, BOLT, CLAW, DROP, FANG, FEATHER, FLAME, LEAF, NEEDLE, NOTE, PETAL, PLATE, RIBBON, RING, SEED, SHARD, SPARK, SPORE, STAR, THORN, VEIL }
enum Motion { BURST, CLOSE, FALL, FAN, FOLD, JET, ORBIT, PULSE, RETURN, RISE, ROLL, SKIP, SNAP, SPIRAL, SWEEP, WAKE }
enum Layout { ARCH, CROWN, PAIR, SINGLE, TRAIL }

const MOVES: Dictionary = {
	# Fire
	"alt_nova_wisp": Vector3i(Shape.STAR, Motion.ORBIT, Layout.CROWN), # Cinder Halo
	"eos_041": Vector3i(Shape.FLAME, Motion.FOLD, Layout.CROWN), # Overheat
	"eos_047": Vector3i(Shape.FLAME, Motion.CLOSE, Layout.PAIR), # Cinder Curse
	"eos_052": Vector3i(Shape.RING, Motion.ROLL, Layout.TRAIL), # Flame Wheel
	"eos_053": Vector3i(Shape.FLAME, Motion.JET, Layout.TRAIL), # Flamethrower
	"eos_149": Vector3i(Shape.FEATHER, Motion.RISE, Layout.ARCH), # Sacred Fire
	"eos_157": Vector3i(Shape.STAR, Motion.BURST, Layout.CROWN), # Fire Blast
	"eos_223": Vector3i(Shape.RING, Motion.RISE, Layout.ARCH), # Sun Ritual
	"eos_230": Vector3i(Shape.VEIL, Motion.FAN, Layout.ARCH), # Heat Wave
	"eos_262": Vector3i(Shape.SPARK, Motion.SKIP, Layout.TRAIL), # Ember
	"eos_272": Vector3i(Shape.PLATE, Motion.BURST, Layout.CROWN), # Blast Burn
	"eos_276": Vector3i(Shape.BLADE, Motion.SWEEP, Layout.PAIR), # Blaze Kick
	"eos_278": Vector3i(Shape.SHARD, Motion.RISE, Layout.TRAIL), # Eruption
	"eos_291": Vector3i(Shape.FLAME, Motion.SPIRAL, Layout.TRAIL), # Fire Spin
	"eos_292": Vector3i(Shape.PLATE, Motion.SNAP, Layout.SINGLE), # Fire Punch
	"eos_517": Vector3i(Shape.FLAME, Motion.WAKE, Layout.TRAIL), # Flare Blitz
	"eos_519": Vector3i(Shape.DROP, Motion.FALL, Layout.CROWN), # Lava Plume
	"eos_522": Vector3i(Shape.FANG, Motion.CLOSE, Layout.PAIR), # Fire Fang
	"eos_524": Vector3i(Shape.SHARD, Motion.ORBIT, Layout.CROWN), # Magma Storm
	"lib_fire_1": Vector3i(Shape.NEEDLE, Motion.JET, Layout.SINGLE), # Ember Dart
	"lib_fire_2": Vector3i(Shape.RIBBON, Motion.JET, Layout.PAIR), # Blazing Torrent
	"lib_fire_3": Vector3i(Shape.SPARK, Motion.SPIRAL, Layout.CROWN), # Cinder Vortex
	"nova_bolt": Vector3i(Shape.STAR, Motion.JET, Layout.SINGLE), # Nova Bolt
	# Water
	"alt_bubblewisp": Vector3i(Shape.DROP, Motion.ORBIT, Layout.SINGLE), # Foam Ring
	"alt_coralcrab": Vector3i(Shape.DROP, Motion.JET, Layout.SINGLE), # Brine Jet
	"alt_jellymancer": Vector3i(Shape.RIBBON, Motion.SNAP, Layout.SINGLE), # Tentacle Flick
	"alt_leviathorn": Vector3i(Shape.NEEDLE, Motion.JET, Layout.SINGLE), # Brackish Lance
	"alt_marrowray": Vector3i(Shape.FANG, Motion.SWEEP, Layout.SINGLE), # Tail Barb
	"alt_reef_pup": Vector3i(Shape.NEEDLE, Motion.SNAP, Layout.SINGLE), # Water Needle
	"alt_tidal_sovereign": Vector3i(Shape.RIBBON, Motion.WAKE, Layout.SINGLE), # Riptide Rush
	"bubble_burst": Vector3i(Shape.DROP, Motion.BURST, Layout.SINGLE), # Bubble Shot
	"eos_012": Vector3i(Shape.DROP, Motion.FALL, Layout.CROWN), # Rain Ritual
	"eos_016": Vector3i(Shape.DROP, Motion.RISE, Layout.SINGLE), # Bubble
	"eos_032": Vector3i(Shape.RIBBON, Motion.SPIRAL, Layout.CROWN), # Whirlpool
	"eos_044": Vector3i(Shape.DROP, Motion.FOLD, Layout.SINGLE), # Octazooka
	"eos_069": Vector3i(Shape.PLATE, Motion.CLOSE, Layout.SINGLE), # Clamp
	"eos_070": Vector3i(Shape.PLATE, Motion.FOLD, Layout.PAIR), # Shell Retreat
	"eos_087": Vector3i(Shape.PLATE, Motion.FALL, Layout.SINGLE), # Crabhammer
	"eos_113": Vector3i(Shape.DROP, Motion.FAN, Layout.SINGLE), # Water Spout
	"eos_156": Vector3i(Shape.DROP, Motion.WAKE, Layout.SINGLE), # Dive
	"eos_158": Vector3i(Shape.RIBBON, Motion.RISE, Layout.TRAIL), # Waterfall
	"eos_159": Vector3i(Shape.VEIL, Motion.SWEEP, Layout.SINGLE), # Muddy Water
	"eos_219": Vector3i(Shape.RIBBON, Motion.FALL, Layout.CROWN), # Surf
	"eos_239": Vector3i(Shape.RING, Motion.SNAP, Layout.SINGLE), # Hydro Cannon
	"eos_240": Vector3i(Shape.RING, Motion.JET, Layout.SINGLE), # Hydro Pump
	"eos_255": Vector3i(Shape.DROP, Motion.SPIRAL, Layout.SINGLE), # Bubblebeam
	"eos_307": Vector3i(Shape.VEIL, Motion.FOLD, Layout.SINGLE), # Dampening Mist
	"eos_308": Vector3i(Shape.NEEDLE, Motion.WAKE, Layout.TRAIL), # Water Gun
	"eos_310": Vector3i(Shape.RING, Motion.PULSE, Layout.SINGLE), # Water Pulse
	"eos_432": Vector3i(Shape.NEEDLE, Motion.WAKE, Layout.PAIR), # Aqua Jet
	"eos_433": Vector3i(Shape.RIBBON, Motion.SWEEP, Layout.SINGLE), # Aqua Tail
	"eos_434": Vector3i(Shape.RING, Motion.ORBIT, Layout.CROWN), # Tidal Halo
	"eos_469": Vector3i(Shape.DROP, Motion.CLOSE, Layout.PAIR), # Brine
	"lib_water_1": Vector3i(Shape.DROP, Motion.SKIP, Layout.SINGLE), # Foam Shot
	"lib_water_2": Vector3i(Shape.STAR, Motion.SPIRAL, Layout.SINGLE), # Pearl Torrent
	"lib_water_3": Vector3i(Shape.PLATE, Motion.RISE, Layout.SINGLE), # Surge Wall
	"reef_bite": Vector3i(Shape.FANG, Motion.SNAP, Layout.SINGLE), # Reef Bite
	"spiral_current": Vector3i(Shape.RIBBON, Motion.JET, Layout.SINGLE), # Spiral Thrust
	"tidal_jaws": Vector3i(Shape.FANG, Motion.CLOSE, Layout.SINGLE), # Tidal Bite
	# Grass
	"alt_grovetitan": Vector3i(Shape.RIBBON, Motion.CLOSE, Layout.SINGLE), # Root Hook
	"alt_hollow_stag": Vector3i(Shape.SHARD, Motion.JET, Layout.SINGLE), # Bark Spear
	"alt_leafwisp": Vector3i(Shape.LEAF, Motion.FAN, Layout.SINGLE), # Razor Leaves
	"alt_rootgnawer": Vector3i(Shape.NEEDLE, Motion.JET, Layout.SINGLE), # Root Needle
	"alt_sporeling": Vector3i(Shape.SEED, Motion.SNAP, Layout.SINGLE), # Cap Bonk
	"alt_vinesnap": Vector3i(Shape.PETAL, Motion.CLOSE, Layout.SINGLE), # Petal Chomp
	"antler_arc": Vector3i(Shape.FANG, Motion.SWEEP, Layout.SINGLE), # Antler Sweep
	"briar_arc": Vector3i(Shape.LEAF, Motion.SKIP, Layout.SINGLE), # Briar Pounce
	"eos_015": Vector3i(Shape.LEAF, Motion.RISE, Layout.SINGLE), # Herbal Purge
	"eos_076": Vector3i(Shape.RIBBON, Motion.RETURN, Layout.PAIR), # Giga Drain
	"eos_079": Vector3i(Shape.SPORE, Motion.FALL, Layout.SINGLE), # Slumber Spores
	"eos_084": Vector3i(Shape.NOTE, Motion.SWEEP, Layout.SINGLE), # Reed Lullaby
	"eos_094": Vector3i(Shape.PETAL, Motion.RISE, Layout.CROWN), # Verdant Renewal
	"eos_124": Vector3i(Shape.SPORE, Motion.PULSE, Layout.SINGLE), # Numbing Pollen
	"eos_135": Vector3i(Shape.DROP, Motion.RETURN, Layout.SINGLE), # Absorb
	"eos_151": Vector3i(Shape.NEEDLE, Motion.RISE, Layout.ARCH), # Sunlance
	"eos_163": Vector3i(Shape.SEED, Motion.JET, Layout.SINGLE), # Seed Volley
	"eos_182": Vector3i(Shape.RIBBON, Motion.SNAP, Layout.SINGLE), # Vine Whip
	"eos_221": Vector3i(Shape.NEEDLE, Motion.SNAP, Layout.SINGLE), # Needle Arm
	"eos_231": Vector3i(Shape.SPORE, Motion.FOLD, Layout.SINGLE), # Drowse Pollen
	"eos_233": Vector3i(Shape.RIBBON, Motion.RISE, Layout.SINGLE), # Rooted Renewal
	"eos_238": Vector3i(Shape.THORN, Motion.BURST, Layout.SINGLE), # Frenzy Plant
	"eos_251": Vector3i(Shape.LEAF, Motion.SWEEP, Layout.SINGLE), # Razor Leaf
	"eos_253": Vector3i(Shape.PETAL, Motion.SPIRAL, Layout.SINGLE), # Petal Frenzy
	"eos_297": Vector3i(Shape.LEAF, Motion.ORBIT, Layout.SINGLE), # Magical Leaf
	"eos_320": Vector3i(Shape.LEAF, Motion.RETURN, Layout.SINGLE), # Mega Drain
	"eos_329": Vector3i(Shape.SEED, Motion.RETURN, Layout.SINGLE), # Siphon Seed
	"eos_336": Vector3i(Shape.BLADE, Motion.SWEEP, Layout.SINGLE), # Leaf Blade
	"eos_351": Vector3i(Shape.VEIL, Motion.CLOSE, Layout.SINGLE), # Cotton Snare
	"eos_441": Vector3i(Shape.SHARD, Motion.FALL, Layout.SINGLE), # Wood Hammer
	"eos_443": Vector3i(Shape.SEED, Motion.PULSE, Layout.ARCH), # Energy Ball
	"eos_458": Vector3i(Shape.RIBBON, Motion.FOLD, Layout.CROWN), # Grass Knot
	"eos_468": Vector3i(Shape.SEED, Motion.BURST, Layout.SINGLE), # Seed Flare
	"eos_486": Vector3i(Shape.SEED, Motion.FALL, Layout.SINGLE), # Seed Bomb
	"eos_504": Vector3i(Shape.SEED, Motion.RISE, Layout.SINGLE), # Awake Seed
	"eos_511": Vector3i(Shape.RIBBON, Motion.SWEEP, Layout.SINGLE), # Power Whip
	"eos_537": Vector3i(Shape.LEAF, Motion.SPIRAL, Layout.CROWN), # Leaf Storm
	"leaf_dart": Vector3i(Shape.LEAF, Motion.JET, Layout.SINGLE), # Leaf Dart
	"lib_grass_1": Vector3i(Shape.THORN, Motion.SNAP, Layout.SINGLE), # Briar Whip
	"lib_grass_2": Vector3i(Shape.BLADE, Motion.RISE, Layout.SINGLE), # Razor Sprout
	"lib_grass_3": Vector3i(Shape.THORN, Motion.RISE, Layout.SINGLE), # Root Quake
	"vine_snap": Vector3i(Shape.THORN, Motion.CLOSE, Layout.SINGLE), # Snap Vine
	# Electric
	"alt_eelstrix": Vector3i(Shape.FANG, Motion.SNAP, Layout.SINGLE), # Static Fang
	"electric_lash": Vector3i(Shape.BOLT, Motion.SWEEP, Layout.SINGLE), # Static Lash
	"eos_064": Vector3i(Shape.BOLT, Motion.FALL, Layout.SINGLE), # Thunder
	"eos_065": Vector3i(Shape.BOLT, Motion.SNAP, Layout.SINGLE), # Thunderpunch
	"eos_128": Vector3i(Shape.SPARK, Motion.FOLD, Layout.SINGLE), # Static Reservoir
	"eos_129": Vector3i(Shape.BOLT, Motion.JET, Layout.SINGLE), # Thunderbolt
	"eos_144": Vector3i(Shape.SPARK, Motion.BURST, Layout.SINGLE), # Spark
	"eos_188": Vector3i(Shape.SPARK, Motion.SNAP, Layout.SINGLE), # Thundershock
	"eos_189": Vector3i(Shape.RING, Motion.FAN, Layout.SINGLE), # Shock Wave
	"eos_192": Vector3i(Shape.BOLT, Motion.CLOSE, Layout.SINGLE), # Static Lock
	"eos_193": Vector3i(Shape.STAR, Motion.JET, Layout.TRAIL), # Zap Cannon
	"eos_354": Vector3i(Shape.BOLT, Motion.WAKE, Layout.SINGLE), # Volt Tackle
	"eos_452": Vector3i(Shape.FANG, Motion.CLOSE, Layout.SINGLE), # Thunder Fang
	"eos_489": Vector3i(Shape.NEEDLE, Motion.JET, Layout.SINGLE), # Charge Beam
	"eos_493": Vector3i(Shape.PLATE, Motion.RISE, Layout.SINGLE), # Magnetic Lift
	"eos_521": Vector3i(Shape.BOLT, Motion.BURST, Layout.CROWN), # Discharge
	"jelly_pulse": Vector3i(Shape.RING, Motion.PULSE, Layout.SINGLE), # Sting Pulse
	"lib_electric_1": Vector3i(Shape.FANG, Motion.JET, Layout.SINGLE), # Static Fang
	"lib_electric_2": Vector3i(Shape.BOLT, Motion.SPIRAL, Layout.SINGLE), # Arc Current
	"lib_electric_3": Vector3i(Shape.BOLT, Motion.FAN, Layout.SINGLE), # Storm Cross
	# Ice
	"alt_crystarok": Vector3i(Shape.SHARD, Motion.JET, Layout.SINGLE), # Crystal Needle
	"eos_002": Vector3i(Shape.SHARD, Motion.ROLL, Layout.SINGLE), # Frost Tumble
	"eos_014": Vector3i(Shape.SHARD, Motion.FALL, Layout.SINGLE), # Frostfall
	"eos_042": Vector3i(Shape.RIBBON, Motion.FAN, Layout.SINGLE), # Aurora Beam
	"eos_088": Vector3i(Shape.VEIL, Motion.FOLD, Layout.SINGLE), # Null Mist
	"eos_097": Vector3i(Shape.NEEDLE, Motion.SWEEP, Layout.SINGLE), # Icy Wind
	"eos_101": Vector3i(Shape.SPORE, Motion.FAN, Layout.SINGLE), # Powder Snow
	"eos_130": Vector3i(Shape.PLATE, Motion.FOLD, Layout.SINGLE), # Clear Veil
	"eos_150": Vector3i(Shape.SHARD, Motion.CLOSE, Layout.SINGLE), # Absolute Frost
	"eos_180": Vector3i(Shape.NEEDLE, Motion.FALL, Layout.ARCH), # Icicle Volley
	"eos_270": Vector3i(Shape.SHARD, Motion.SPIRAL, Layout.CROWN), # Blizzard
	"eos_344": Vector3i(Shape.PLATE, Motion.SNAP, Layout.SINGLE), # Ice Punch
	"eos_345": Vector3i(Shape.SHARD, Motion.WAKE, Layout.SINGLE), # Ice Beam
	"eos_461": Vector3i(Shape.FANG, Motion.CLOSE, Layout.SINGLE), # Ice Fang
	"eos_462": Vector3i(Shape.SHARD, Motion.SNAP, Layout.SINGLE), # Ice Shard
	"eos_535": Vector3i(Shape.SHARD, Motion.RETURN, Layout.SINGLE), # Frozen Retort
	"lib_ice_1": Vector3i(Shape.NEEDLE, Motion.JET, Layout.SINGLE), # Frost Needle
	"lib_ice_2": Vector3i(Shape.PLATE, Motion.JET, Layout.SINGLE), # Glacier Ray
	"lib_ice_3": Vector3i(Shape.STAR, Motion.SPIRAL, Layout.SINGLE), # Snow Spiral
	"prism_shatter": Vector3i(Shape.SHARD, Motion.BURST, Layout.SINGLE), # Prism Smash
	# Rock
	"alt_astro_golem": Vector3i(Shape.SHARD, Motion.BURST, Layout.SINGLE), # Gravel Nova
	"alt_mossmite": Vector3i(Shape.SEED, Motion.FAN, Layout.SINGLE), # Pebble Scatter
	"alt_shellguard": Vector3i(Shape.PLATE, Motion.ROLL, Layout.SINGLE), # Shell Disc
	"eos_028": Vector3i(Shape.SHARD, Motion.SKIP, Layout.SINGLE), # Rock Throw
	"eos_030": Vector3i(Shape.SHARD, Motion.FALL, Layout.TRAIL), # Rock Slide
	"eos_073": Vector3i(Shape.PLATE, Motion.CLOSE, Layout.SINGLE), # Rock Tomb
	"eos_093": Vector3i(Shape.PLATE, Motion.RISE, Layout.SINGLE), # Ancientpower
	"eos_105": Vector3i(Shape.SHARD, Motion.ROLL, Layout.SINGLE), # Boulder Tumble
	"eos_141": Vector3i(Shape.SPORE, Motion.SPIRAL, Layout.CROWN), # Dune Storm
	"eos_350": Vector3i(Shape.SHARD, Motion.JET, Layout.SINGLE), # Stone Volley
	"eos_453": Vector3i(Shape.SHARD, Motion.SNAP, Layout.SINGLE), # Rock Wrecker
	"eos_480": Vector3i(Shape.THORN, Motion.FOLD, Layout.SINGLE), # Hidden Crags
	"eos_481": Vector3i(Shape.NEEDLE, Motion.RISE, Layout.SINGLE), # Stone Edge
	"eos_512": Vector3i(Shape.STAR, Motion.JET, Layout.SINGLE), # Power Gem
	"eos_533": Vector3i(Shape.PLATE, Motion.WAKE, Layout.SINGLE), # Head Smash
	"eos_540": Vector3i(Shape.STAR, Motion.SWEEP, Layout.SINGLE), # Polished Stone
	"lib_rock_1": Vector3i(Shape.SEED, Motion.JET, Layout.SINGLE), # Pebble Shot
	"lib_rock_2": Vector3i(Shape.SHARD, Motion.WAKE, Layout.SINGLE), # Boulder Rush
	"lib_rock_3": Vector3i(Shape.PLATE, Motion.FALL, Layout.SINGLE), # Crystal Avalanche
	"meteor_fist": Vector3i(Shape.STAR, Motion.FALL, Layout.SINGLE), # Meteor Fist
	"rolling_moss": Vector3i(Shape.LEAF, Motion.ROLL, Layout.SINGLE), # Moss Crash
	"shell_impact": Vector3i(Shape.PLATE, Motion.SNAP, Layout.SINGLE), # Shell Bash
	# Ground
	"eos_008": Vector3i(Shape.SHARD, Motion.WAKE, Layout.SINGLE), # Burrow Strike
	"eos_118": Vector3i(Shape.RING, Motion.PULSE, Layout.SINGLE), # Tectonic Pulse
	"eos_131": Vector3i(Shape.BLADE, Motion.FOLD, Layout.SINGLE), # Fault Rift
	"eos_142": Vector3i(Shape.SPORE, Motion.FAN, Layout.TRAIL), # Dust Flick
	"eos_143": Vector3i(Shape.SPORE, Motion.CLOSE, Layout.SINGLE), # Sand Tomb
	"eos_212": Vector3i(Shape.VEIL, Motion.FALL, Layout.SINGLE), # Grounding Mist
	"eos_213": Vector3i(Shape.DROP, Motion.SWEEP, Layout.SINGLE), # Mud Slap
	"eos_285": Vector3i(Shape.PLATE, Motion.FAN, Layout.SINGLE), # Bone Flurry
	"eos_289": Vector3i(Shape.PLATE, Motion.SWEEP, Layout.SINGLE), # Bone Club
	"eos_290": Vector3i(Shape.BLADE, Motion.RETURN, Layout.SINGLE), # Returning Bone
	"eos_295": Vector3i(Shape.THORN, Motion.RISE, Layout.SINGLE), # Thorn Tile
	"eos_296": Vector3i(Shape.SHARD, Motion.BURST, Layout.CROWN), # Seismic Surge
	"eos_299": Vector3i(Shape.DROP, Motion.JET, Layout.SINGLE), # Mud Shot
	"eos_484": Vector3i(Shape.SHARD, Motion.RISE, Layout.SINGLE), # Earth Power
	"eos_501": Vector3i(Shape.DROP, Motion.FALL, Layout.SINGLE), # Mud Bomb
	"lib_ground_1": Vector3i(Shape.PLATE, Motion.SNAP, Layout.SINGLE), # Fissure Slam
	"lib_ground_2": Vector3i(Shape.NEEDLE, Motion.SPIRAL, Layout.SINGLE), # Sand Drill
	"lib_ground_3": Vector3i(Shape.NEEDLE, Motion.JET, Layout.SINGLE), # Mud Lance
	"timber_shock": Vector3i(Shape.SHARD, Motion.FALL, Layout.SINGLE), # Timber Slam
	"tusk_sweep": Vector3i(Shape.FANG, Motion.SWEEP, Layout.SINGLE), # Root Tusk
	# Flying
	"alt_lunamoth": Vector3i(Shape.FEATHER, Motion.ORBIT, Layout.SINGLE), # Moon Wing
	"alt_nebulwing": Vector3i(Shape.RING, Motion.BURST, Layout.SINGLE), # Echo Burst
	"alt_sylphowl": Vector3i(Shape.CLAW, Motion.SWEEP, Layout.SINGLE), # Talon Rake
	"eos_036": Vector3i(Shape.BLADE, Motion.FAN, Layout.SINGLE), # Air Cutter
	"eos_040": Vector3i(Shape.PLATE, Motion.RETURN, Layout.SINGLE), # Mirror Veil
	"eos_057": Vector3i(Shape.VEIL, Motion.SPIRAL, Layout.SINGLE), # Gust
	"eos_100": Vector3i(Shape.FEATHER, Motion.RISE, Layout.SINGLE), # Skyfall Charge
	"eos_153": Vector3i(Shape.FEATHER, Motion.FALL, Layout.SINGLE), # Aerial Dive
	"eos_174": Vector3i(Shape.NEEDLE, Motion.SNAP, Layout.SINGLE), # Peck
	"eos_178": Vector3i(Shape.FEATHER, Motion.SWEEP, Layout.ARCH), # Wing Attack
	"eos_179": Vector3i(Shape.BLADE, Motion.WAKE, Layout.SINGLE), # Aerial Ace
	"eos_205": Vector3i(Shape.PLATE, Motion.FALL, Layout.SINGLE), # Vault Crash
	"eos_211": Vector3i(Shape.NEEDLE, Motion.SPIRAL, Layout.SINGLE), # Drill Peck
	"eos_267": Vector3i(Shape.FEATHER, Motion.FOLD, Layout.SINGLE), # Feather Veil
	"eos_353": Vector3i(Shape.RIBBON, Motion.JET, Layout.SINGLE), # Aeroblast
	"eos_442": Vector3i(Shape.BLADE, Motion.JET, Layout.CROWN), # Air Slash
	"eos_444": Vector3i(Shape.RIBBON, Motion.WAKE, Layout.SINGLE), # Wind Escort
	"eos_446": Vector3i(Shape.NOTE, Motion.SKIP, Layout.SINGLE), # Chatter
	"eos_456": Vector3i(Shape.VEIL, Motion.FAN, Layout.SINGLE), # Clear Gust
	"eos_490": Vector3i(Shape.FANG, Motion.SNAP, Layout.SINGLE), # Pluck
	"eos_509": Vector3i(Shape.FEATHER, Motion.FOLD, Layout.ARCH), # Feather Rest
	"eos_518": Vector3i(Shape.FEATHER, Motion.WAKE, Layout.SINGLE), # Brave Bird
	"feather_fan": Vector3i(Shape.FEATHER, Motion.FAN, Layout.SINGLE), # Feather Needle
	"fin_slice": Vector3i(Shape.BLADE, Motion.SWEEP, Layout.SINGLE), # Fin Slice
	"lib_flying_1": Vector3i(Shape.FEATHER, Motion.JET, Layout.SINGLE), # Feather Needle
	"lib_flying_2": Vector3i(Shape.BLADE, Motion.SPIRAL, Layout.SINGLE), # Gale Scythe
	"lib_flying_3": Vector3i(Shape.RING, Motion.SPIRAL, Layout.SINGLE), # Cyclone Ring
	# Fairy
	"alt_celestial_guardian": Vector3i(Shape.BLADE, Motion.ORBIT, Layout.SINGLE), # Halo Blade
	"alt_starlit_pup": Vector3i(Shape.SPARK, Motion.SKIP, Layout.SINGLE), # Comet Spark
	"celestial_verdict": Vector3i(Shape.STAR, Motion.FALL, Layout.SINGLE), # Celestial Verdict
	"comet_drop": Vector3i(Shape.STAR, Motion.WAKE, Layout.SINGLE), # Comet Drop
	"lib_fairy_1": Vector3i(Shape.SPARK, Motion.JET, Layout.SINGLE), # Glimmer Shot
	"lib_fairy_2": Vector3i(Shape.PETAL, Motion.ORBIT, Layout.SINGLE), # Pixie Halo
	"lib_fairy_3": Vector3i(Shape.SHARD, Motion.FOLD, Layout.SINGLE), # Moon Prism
	"lunar_dust": Vector3i(Shape.SPORE, Motion.RISE, Layout.SINGLE), # Lunar Dust
	"star_kick": Vector3i(Shape.STAR, Motion.SWEEP, Layout.SINGLE), # Star Kick
	# Ghost
	"eos_005": Vector3i(Shape.VEIL, Motion.CLOSE, Layout.SINGLE), # Dread Dream
	"eos_013": Vector3i(Shape.RIBBON, Motion.JET, Layout.SINGLE), # Mirage Ray
	"eos_035": Vector3i(Shape.DROP, Motion.RETURN, Layout.SINGLE), # Essence Drain
	"eos_046": Vector3i(Shape.SPARK, Motion.SNAP, Layout.ARCH), # Astonish
	"eos_049": Vector3i(Shape.RING, Motion.FOLD, Layout.SINGLE), # Final Grudge
	"eos_120": Vector3i(Shape.RIBBON, Motion.SWEEP, Layout.SINGLE), # Lick
	"eos_126": Vector3i(Shape.PLATE, Motion.SNAP, Layout.SINGLE), # Shadow Punch
	"eos_127": Vector3i(Shape.SEED, Motion.ORBIT, Layout.SINGLE), # Shadow Ball
	"eos_216": Vector3i(Shape.RING, Motion.RETURN, Layout.SINGLE), # Night Echo
	"eos_313": Vector3i(Shape.RIBBON, Motion.CLOSE, Layout.SINGLE), # Fate Link
	"eos_437": Vector3i(Shape.VEIL, Motion.FAN, Layout.SINGLE), # Ominous Wind
	"eos_451": Vector3i(Shape.VEIL, Motion.WAKE, Layout.TRAIL), # Shadow Sneak
	"eos_476": Vector3i(Shape.CLAW, Motion.SWEEP, Layout.SINGLE), # Shadow Claw
	"eos_477": Vector3i(Shape.BLADE, Motion.FOLD, Layout.SINGLE), # Shade Rift
	"lib_ghost_1": Vector3i(Shape.CLAW, Motion.SNAP, Layout.SINGLE), # Shade Claw
	"lib_ghost_2": Vector3i(Shape.RIBBON, Motion.SPIRAL, Layout.SINGLE), # Phantom Thread
	"lib_ghost_3": Vector3i(Shape.PETAL, Motion.BURST, Layout.SINGLE), # Spectral Bloom
	"sonic_cone": Vector3i(Shape.RING, Motion.FAN, Layout.SINGLE), # Void Screech
	# Poison
	"alt_anemoneye": Vector3i(Shape.THORN, Motion.FAN, Layout.SINGLE), # Nettle Bloom
	"alt_fungal_monarch": Vector3i(Shape.SPORE, Motion.JET, Layout.SINGLE), # Royal Spore Jet
	"eos_147": Vector3i(Shape.VEIL, Motion.RISE, Layout.SINGLE), # Smog
	"eos_196": Vector3i(Shape.VEIL, Motion.FOLD, Layout.SINGLE), # Venom Mist
	"eos_197": Vector3i(Shape.DROP, Motion.CLOSE, Layout.SINGLE), # Virulent Hex
	"eos_198": Vector3i(Shape.FANG, Motion.CLOSE, Layout.SINGLE), # Poison Fang
	"eos_199": Vector3i(Shape.SPORE, Motion.FALL, Layout.SINGLE), # Venom Pollen
	"eos_200": Vector3i(Shape.NEEDLE, Motion.JET, Layout.SINGLE), # Poison Sting
	"eos_202": Vector3i(Shape.PLATE, Motion.FOLD, Layout.SINGLE), # Acid Shell
	"eos_279": Vector3i(Shape.DROP, Motion.SKIP, Layout.SINGLE), # Sludge
	"eos_280": Vector3i(Shape.DROP, Motion.BURST, Layout.SINGLE), # Sludge Bomb
	"eos_283": Vector3i(Shape.THORN, Motion.SWEEP, Layout.SINGLE), # Poison Tail
	"eos_332": Vector3i(Shape.DROP, Motion.JET, Layout.SINGLE), # Acid
	"eos_438": Vector3i(Shape.RIBBON, Motion.CLOSE, Layout.PAIR), # Nullifying Venom
	"eos_459": Vector3i(Shape.BLADE, Motion.FAN, Layout.SINGLE), # Cross Poison
	"eos_485": Vector3i(Shape.DROP, Motion.FALL, Layout.SINGLE), # Gunk Shot
	"eos_495": Vector3i(Shape.THORN, Motion.SNAP, Layout.SINGLE), # Poison Jab
	"eos_496": Vector3i(Shape.THORN, Motion.FOLD, Layout.SINGLE), # Venom Tile
	"lib_poison_1": Vector3i(Shape.DROP, Motion.SNAP, Layout.SINGLE), # Venom Flick
	"lib_poison_2": Vector3i(Shape.RIBBON, Motion.SWEEP, Layout.SINGLE), # Acid Arc
	"lib_poison_3": Vector3i(Shape.PETAL, Motion.RISE, Layout.SINGLE), # Toxic Bloom
	"royal_spores": Vector3i(Shape.SPORE, Motion.ORBIT, Layout.SINGLE), # Spore Crown
	"spore_cloud": Vector3i(Shape.SPORE, Motion.BURST, Layout.SINGLE), # Spore Puff
	"tentacle_snare": Vector3i(Shape.RIBBON, Motion.SPIRAL, Layout.SINGLE), # Tentacle Snare
	# Bug
	"alt_thornbeetle": Vector3i(Shape.FANG, Motion.SWEEP, Layout.SINGLE), # Mandible Cut
	"alt_voidspider": Vector3i(Shape.RIBBON, Motion.JET, Layout.SINGLE), # Silk Dart
	"double_pincer": Vector3i(Shape.FANG, Motion.SNAP, Layout.SINGLE), # Claw Snap
	"eos_023": Vector3i(Shape.RIBBON, Motion.RETURN, Layout.SINGLE), # Silk Drag
	"eos_080": Vector3i(Shape.FANG, Motion.RETURN, Layout.SINGLE), # Leech Life
	"eos_082": Vector3i(Shape.FEATHER, Motion.FAN, Layout.SINGLE), # Silver Wind
	"eos_086": Vector3i(Shape.RIBBON, Motion.CLOSE, Layout.TRAIL), # Silken Anchor
	"eos_114": Vector3i(Shape.NEEDLE, Motion.JET, Layout.SINGLE), # Signal Beam
	"eos_164": Vector3i(Shape.NEEDLE, Motion.FAN, Layout.PAIR), # Twin Needles
	"eos_288": Vector3i(Shape.SPARK, Motion.RISE, Layout.SINGLE), # Glow Focus
	"eos_306": Vector3i(Shape.THORN, Motion.JET, Layout.SINGLE), # Pin Volley
	"eos_323": Vector3i(Shape.FANG, Motion.WAKE, Layout.SINGLE), # Megahorn
	"eos_346": Vector3i(Shape.CLAW, Motion.FAN, Layout.SINGLE), # Double Rake
	"eos_449": Vector3i(Shape.PETAL, Motion.FOLD, Layout.SINGLE), # Hive Renewal
	"eos_460": Vector3i(Shape.NEEDLE, Motion.BURST, Layout.CROWN), # Attack Order
	"eos_470": Vector3i(Shape.BLADE, Motion.CLOSE, Layout.SINGLE), # X Scissor
	"eos_502": Vector3i(Shape.RIBBON, Motion.WAKE, Layout.SINGLE), # U Turn
	"eos_520": Vector3i(Shape.PLATE, Motion.ORBIT, Layout.CROWN), # Swarm Ward
	"eos_529": Vector3i(Shape.FANG, Motion.CLOSE, Layout.SINGLE), # Bug Bite
	"eos_530": Vector3i(Shape.RING, Motion.PULSE, Layout.SINGLE), # Bug Buzz
	"horn_ram": Vector3i(Shape.THORN, Motion.WAKE, Layout.SINGLE), # Thorn Ram
	"lib_bug_1": Vector3i(Shape.RIBBON, Motion.FOLD, Layout.SINGLE), # Silk Snare
	"lib_bug_2": Vector3i(Shape.PLATE, Motion.WAKE, Layout.SINGLE), # Carapace Charge
	"lib_bug_3": Vector3i(Shape.FEATHER, Motion.FALL, Layout.SINGLE), # Wing Scales
	# Steel
	"eos_001": Vector3i(Shape.PLATE, Motion.SWEEP, Layout.SINGLE), # Iron Tail
	"eos_083": Vector3i(Shape.RING, Motion.PULSE, Layout.SINGLE), # Resonant Metal
	"eos_103": Vector3i(Shape.STAR, Motion.SNAP, Layout.SINGLE), # Meteor Mash
	"eos_186": Vector3i(Shape.PLATE, Motion.FOLD, Layout.SINGLE), # Iron Shell
	"eos_244": Vector3i(Shape.FEATHER, Motion.SWEEP, Layout.SINGLE), # Steel Wing
	"eos_256": Vector3i(Shape.RING, Motion.CLOSE, Layout.SINGLE), # Fate Seal
	"eos_325": Vector3i(Shape.CLAW, Motion.SNAP, Layout.SINGLE), # Metal Claw
	"eos_431": Vector3i(Shape.PLATE, Motion.WAKE, Layout.SINGLE), # Iron Head
	"eos_475": Vector3i(Shape.PLATE, Motion.ROLL, Layout.SINGLE), # Gyro Ball
	"eos_510": Vector3i(Shape.NEEDLE, Motion.WAKE, Layout.SINGLE), # Bullet Punch
	"eos_523": Vector3i(Shape.SEED, Motion.CLOSE, Layout.SINGLE), # Magnet Bomb
	"eos_527": Vector3i(Shape.PLATE, Motion.JET, Layout.SINGLE), # Mirror Shot
	"eos_532": Vector3i(Shape.PLATE, Motion.RETURN, Layout.SINGLE), # Metal Rebound
	"eos_536": Vector3i(Shape.STAR, Motion.JET, Layout.SINGLE), # Flash Cannon
	"lib_steel_1": Vector3i(Shape.BLADE, Motion.SWEEP, Layout.SINGLE), # Iron Edge
	"lib_steel_2": Vector3i(Shape.NEEDLE, Motion.JET, Layout.SINGLE), # Alloy Spear
	"lib_steel_3": Vector3i(Shape.BLADE, Motion.FALL, Layout.SINGLE), # Metal Storm
	# Dragon
	"alt_orbitserpent": Vector3i(Shape.FANG, Motion.ORBIT, Layout.SINGLE), # Ring Fang
	"eos_091": Vector3i(Shape.CLAW, Motion.SPIRAL, Layout.SINGLE), # Draconic Frenzy
	"eos_162": Vector3i(Shape.RIBBON, Motion.SPIRAL, Layout.ARCH), # Twister
	"eos_208": Vector3i(Shape.CLAW, Motion.SWEEP, Layout.SINGLE), # Dragon Claw
	"eos_341": Vector3i(Shape.FLAME, Motion.BURST, Layout.SINGLE), # Drake Wrath
	"eos_342": Vector3i(Shape.FLAME, Motion.JET, Layout.SINGLE), # Dragonbreath
	"eos_343": Vector3i(Shape.RIBBON, Motion.RISE, Layout.SINGLE), # Drake Rhythm
	"eos_435": Vector3i(Shape.BLADE, Motion.FOLD, Layout.SINGLE), # Spacial Rend
	"eos_494": Vector3i(Shape.RING, Motion.BURST, Layout.CROWN), # Roar Of Time
	"eos_498": Vector3i(Shape.FANG, Motion.WAKE, Layout.SINGLE), # Dragon Rush
	"eos_538": Vector3i(Shape.STAR, Motion.FALL, Layout.SINGLE), # Draco Meteor
	"eos_539": Vector3i(Shape.RING, Motion.JET, Layout.SINGLE), # Dragon Pulse
	"lib_dragon_1": Vector3i(Shape.CLAW, Motion.SNAP, Layout.SINGLE), # Drake Claw
	"lib_dragon_2": Vector3i(Shape.FLAME, Motion.FAN, Layout.SINGLE), # Drake Breath
	"lib_dragon_3": Vector3i(Shape.FANG, Motion.CLOSE, Layout.SINGLE), # Orbit Fang
	# Dark
	"abyss_grasp": Vector3i(Shape.FANG, Motion.FOLD, Layout.SINGLE), # Abyss Crush
	"alt_abyss_colossus": Vector3i(Shape.VEIL, Motion.FOLD, Layout.SINGLE), # Ink Veil
	"alt_lunar_prowler": Vector3i(Shape.CLAW, Motion.SKIP, Layout.SINGLE), # Shadow Pounce
	"eos_022": Vector3i(Shape.RING, Motion.CLOSE, Layout.SINGLE), # Silencing Seal
	"eos_033": Vector3i(Shape.VEIL, Motion.FALL, Layout.SINGLE), # Sorrow Veil
	"eos_038": Vector3i(Shape.NEEDLE, Motion.FOLD, Layout.SINGLE), # Pursuer Stance
	"eos_043": Vector3i(Shape.STAR, Motion.CLOSE, Layout.SINGLE), # Last Eclipse
	"eos_045": Vector3i(Shape.NOTE, Motion.ORBIT, Layout.SINGLE), # False Praise
	"eos_062": Vector3i(Shape.FANG, Motion.SNAP, Layout.SINGLE), # Crunch
	"eos_063": Vector3i(Shape.FANG, Motion.CLOSE, Layout.SINGLE), # Bite
	"eos_167": Vector3i(Shape.VEIL, Motion.WAKE, Layout.SINGLE), # Faint Attack
	"eos_172": Vector3i(Shape.NOTE, Motion.BURST, Layout.SINGLE), # Defiant Call
	"eos_214": Vector3i(Shape.RIBBON, Motion.RETURN, Layout.SINGLE), # Thief
	"eos_249": Vector3i(Shape.CLAW, Motion.RETURN, Layout.SINGLE), # Disarming Swipe
	"eos_269": Vector3i(Shape.RING, Motion.SKIP, Layout.SINGLE), # Rally Warp
	"eos_334": Vector3i(Shape.STAR, Motion.RETURN, Layout.SINGLE), # Stolen Blessing
	"eos_436": Vector3i(Shape.RING, Motion.BURST, Layout.SINGLE), # Dark Pulse
	"eos_445": Vector3i(Shape.PLATE, Motion.FALL, Layout.SINGLE), # Punishment
	"eos_466": Vector3i(Shape.THORN, Motion.FOLD, Layout.SINGLE), # Supply Seal
	"eos_472": Vector3i(Shape.BLADE, Motion.RETURN, Layout.SINGLE), # Reprisal
	"eos_482": Vector3i(Shape.RIBBON, Motion.ORBIT, Layout.SINGLE), # Shadow Exchange
	"eos_483": Vector3i(Shape.VEIL, Motion.RISE, Layout.SINGLE), # Night Veil
	"eos_488": Vector3i(Shape.PLATE, Motion.SNAP, Layout.SINGLE), # Assurance
	"eos_491": Vector3i(Shape.BLADE, Motion.SWEEP, Layout.SINGLE), # Night Slash
	"eos_503": Vector3i(Shape.SHARD, Motion.FALL, Layout.TRAIL), # Shadow Toss
	"eos_515": Vector3i(Shape.CLAW, Motion.SNAP, Layout.SINGLE), # Sucker Punch
	"eos_542": Vector3i(Shape.STAR, Motion.FOLD, Layout.SINGLE), # Schemer's Focus
	"gravity_web": Vector3i(Shape.RIBBON, Motion.CLOSE, Layout.SINGLE), # Gravity Web
	"lib_dark_1": Vector3i(Shape.FANG, Motion.JET, Layout.SINGLE), # Shadow Fang
	"lib_dark_2": Vector3i(Shape.BLADE, Motion.FOLD, Layout.SINGLE), # Night Rift
	"lib_dark_3": Vector3i(Shape.RING, Motion.PULSE, Layout.SINGLE), # Void Pulse
	"moon_claw": Vector3i(Shape.CLAW, Motion.SWEEP, Layout.SINGLE), # Moon Claw
	# Fighting
	"eos_007": Vector3i(Shape.RIBBON, Motion.RETURN, Layout.SINGLE), # Redirecting Grip
	"eos_029": Vector3i(Shape.SHARD, Motion.BURST, Layout.SINGLE), # Stonebreaker
	"eos_051": Vector3i(Shape.PLATE, Motion.RETURN, Layout.SINGLE), # Retaliation
	"eos_068": Vector3i(Shape.BLADE, Motion.SWEEP, Layout.SINGLE), # Karate Chop
	"eos_072": Vector3i(Shape.PLATE, Motion.CLOSE, Layout.SINGLE), # Brick Break
	"eos_075": Vector3i(Shape.PLATE, Motion.FOLD, Layout.SINGLE), # Focused Fist
	"eos_077": Vector3i(Shape.RING, Motion.RETURN, Layout.SINGLE), # Reversal
	"eos_090": Vector3i(Shape.BLADE, Motion.CLOSE, Layout.TRAIL), # Cross Chop
	"eos_092": Vector3i(Shape.BLADE, Motion.SKIP, Layout.SINGLE), # Low Kick
	"eos_116": Vector3i(Shape.RIBBON, Motion.ROLL, Layout.SINGLE), # Submission
	"eos_136": Vector3i(Shape.PLATE, Motion.RISE, Layout.TRAIL), # Sky Uppercut
	"eos_170": Vector3i(Shape.RING, Motion.FALL, Layout.SINGLE), # Seismic Grip
	"eos_175": Vector3i(Shape.PLATE, Motion.FAN, Layout.SINGLE), # Rapid Palms
	"eos_204": Vector3i(Shape.BLADE, Motion.RISE, Layout.SINGLE), # Jump Kick
	"eos_206": Vector3i(Shape.BLADE, Motion.FALL, Layout.SINGLE), # Hi Jump Kick
	"eos_210": Vector3i(Shape.CLAW, Motion.SPIRAL, Layout.SINGLE), # Triple Talon
	"eos_222": Vector3i(Shape.BLADE, Motion.SNAP, Layout.PAIR), # Twin Kick
	"eos_243": Vector3i(Shape.STAR, Motion.BURST, Layout.SINGLE), # Superpower
	"eos_246": Vector3i(Shape.PLATE, Motion.BURST, Layout.SINGLE), # Dynamicpunch
	"eos_265": Vector3i(Shape.RING, Motion.FOLD, Layout.SINGLE), # Mighty Stance
	"eos_300": Vector3i(Shape.PLATE, Motion.JET, Layout.SINGLE), # Mach Punch
	"eos_303": Vector3i(Shape.BLADE, Motion.ROLL, Layout.SINGLE), # Rolling Kick
	"eos_305": Vector3i(Shape.PLATE, Motion.ORBIT, Layout.SINGLE), # Deflect
	"eos_340": Vector3i(Shape.SHARD, Motion.RETURN, Layout.SINGLE), # Vengeance
	"eos_430": Vector3i(Shape.PLATE, Motion.FALL, Layout.SINGLE), # Hammer Arm
	"eos_440": Vector3i(Shape.CLAW, Motion.BURST, Layout.SINGLE), # Close Combat
	"eos_454": Vector3i(Shape.RING, Motion.JET, Layout.SINGLE), # Focus Blast
	"eos_479": Vector3i(Shape.RING, Motion.FAN, Layout.SINGLE), # Vacuum Wave
	"eos_500": Vector3i(Shape.DROP, Motion.RETURN, Layout.PAIR), # Drain Punch
	"eos_507": Vector3i(Shape.RING, Motion.SNAP, Layout.SINGLE), # Force Palm
	"eos_508": Vector3i(Shape.SEED, Motion.JET, Layout.SINGLE), # Aura Sphere
	"eos_531": Vector3i(Shape.PLATE, Motion.SWEEP, Layout.SINGLE), # Wake Up Slap
	"lib_fighting_1": Vector3i(Shape.RING, Motion.BURST, Layout.SINGLE), # Palm Burst
	"lib_fighting_2": Vector3i(Shape.BLADE, Motion.ORBIT, Layout.SINGLE), # Crescent Kick
	"lib_fighting_3": Vector3i(Shape.STAR, Motion.SNAP, Layout.SINGLE), # Spirit Fist
	# Psychic
	"eos_095": Vector3i(Shape.RIBBON, Motion.WAKE, Layout.SINGLE), # Fleet Mind
	"eos_099": Vector3i(Shape.STAR, Motion.ORBIT, Layout.SINGLE), # Astral Ward
	"eos_107": Vector3i(Shape.RIBBON, Motion.JET, Layout.SINGLE), # Psybeam
	"eos_108": Vector3i(Shape.RING, Motion.PULSE, Layout.SINGLE), # Mind Ripple
	"eos_109": Vector3i(Shape.RING, Motion.CLOSE, Layout.SINGLE), # Psychic
	"eos_110": Vector3i(Shape.STAR, Motion.BURST, Layout.SINGLE), # Psycho Boost
	"eos_111": Vector3i(Shape.RING, Motion.FOLD, Layout.SINGLE), # Dream Gaze
	"eos_133": Vector3i(Shape.STAR, Motion.SPIRAL, Layout.SINGLE), # Extrasensory
	"eos_137": Vector3i(Shape.STAR, Motion.RETURN, Layout.SINGLE), # Talent Exchange
	"eos_146": Vector3i(Shape.VEIL, Motion.SPIRAL, Layout.SINGLE), # Mind Distortion
	"eos_187": Vector3i(Shape.RING, Motion.SKIP, Layout.SINGLE), # Phase Step
	"eos_209": Vector3i(Shape.PLATE, Motion.RETURN, Layout.SINGLE), # Relic Exchange
	"eos_215": Vector3i(Shape.VEIL, Motion.FOLD, Layout.SINGLE), # Blank Mind
	"eos_220": Vector3i(Shape.PLATE, Motion.ORBIT, Layout.SINGLE), # Talent Mimic
	"eos_232": Vector3i(Shape.PETAL, Motion.FOLD, Layout.SINGLE), # Deep Rest
	"eos_234": Vector3i(Shape.RIBBON, Motion.CLOSE, Layout.SINGLE), # Confusion
	"eos_258": Vector3i(Shape.PLATE, Motion.RISE, Layout.ARCH), # Mind Barrier
	"eos_259": Vector3i(Shape.PLATE, Motion.FOLD, Layout.SINGLE), # Arcane Ward
	"eos_266": Vector3i(Shape.THORN, Motion.CLOSE, Layout.SINGLE), # Stasis Seal
	"eos_298": Vector3i(Shape.PLATE, Motion.SWEEP, Layout.SINGLE), # Arcane Reflection
	"eos_309": Vector3i(Shape.SEED, Motion.JET, Layout.SINGLE), # Mist Ball
	"eos_316": Vector3i(Shape.BLADE, Motion.RETURN, Layout.SINGLE), # Arcane Reversal
	"eos_317": Vector3i(Shape.RING, Motion.FAN, Layout.SINGLE), # Foresight Pulse
	"eos_319": Vector3i(Shape.STAR, Motion.FOLD, Layout.SINGLE), # Tranquil Focus
	"eos_331": Vector3i(Shape.DROP, Motion.RETURN, Layout.SINGLE), # Dream Eater
	"eos_333": Vector3i(Shape.NEEDLE, Motion.RISE, Layout.SINGLE), # Inner Focus
	"eos_335": Vector3i(Shape.STAR, Motion.JET, Layout.SINGLE), # Luster Purge
	"eos_338": Vector3i(Shape.PLATE, Motion.CLOSE, Layout.SINGLE), # Physical Ward
	"eos_439": Vector3i(Shape.PETAL, Motion.RETURN, Layout.SINGLE), # Life Offering
	"eos_448": Vector3i(Shape.RING, Motion.RETURN, Layout.SINGLE), # Ward Exchange
	"eos_450": Vector3i(Shape.THORN, Motion.FOLD, Layout.CROWN), # Recovery Seal
	"eos_463": Vector3i(Shape.BLADE, Motion.SWEEP, Layout.SINGLE), # Psycho Cut
	"eos_464": Vector3i(Shape.RIBBON, Motion.RETURN, Layout.SINGLE), # Burden Transfer
	"eos_473": Vector3i(Shape.PLATE, Motion.WAKE, Layout.SINGLE), # Zen Headbutt
	"eos_478": Vector3i(Shape.PLATE, Motion.FALL, Layout.SINGLE), # Gravity Field
	"eos_499": Vector3i(Shape.RING, Motion.SPIRAL, Layout.SINGLE), # Tempo Rift
	"eos_506": Vector3i(Shape.DROP, Motion.ORBIT, Layout.SINGLE), # Balance Exchange
	"eos_513": Vector3i(Shape.BLADE, Motion.ORBIT, Layout.SINGLE), # Force Exchange
	"eos_514": Vector3i(Shape.RIBBON, Motion.FOLD, Layout.SINGLE), # Inverted Stance
	"eos_526": Vector3i(Shape.PETAL, Motion.RISE, Layout.SINGLE), # Moon Renewal
	"eos_528": Vector3i(Shape.STAR, Motion.FAN, Layout.SINGLE), # Mind Reveal
	"lib_psychic_1": Vector3i(Shape.NEEDLE, Motion.JET, Layout.SINGLE), # Mind Spear
	"lib_psychic_2": Vector3i(Shape.VEIL, Motion.PULSE, Layout.SINGLE), # Mirage Pulse
	"lib_psychic_3": Vector3i(Shape.SHARD, Motion.CLOSE, Layout.SINGLE), # Astral Crush
	"orbit_lash": Vector3i(Shape.RIBBON, Motion.ORBIT, Layout.SINGLE), # Orbit Lash
	# Normal
	"alt_bramble_pup": Vector3i(Shape.CLAW, Motion.SNAP, Layout.SINGLE), # Thorn Scratch
	"alt_comet_hare": Vector3i(Shape.STAR, Motion.SWEEP, Layout.SINGLE), # Lunar Kick
	"basic_strike": Vector3i(Shape.PLATE, Motion.SNAP, Layout.SINGLE), # Basic Strike
	"eos_003": Vector3i(Shape.VEIL, Motion.FALL, Layout.SINGLE), # Drowsy Hex
	"eos_004": Vector3i(Shape.PETAL, Motion.CLOSE, Layout.SINGLE), # Dream Charm
	"eos_006": Vector3i(Shape.STAR, Motion.RISE, Layout.SINGLE), # Dawn Renewal
	"eos_009": Vector3i(Shape.CLAW, Motion.SPIRAL, Layout.SINGLE), # Wild Flurry
	"eos_010": Vector3i(Shape.SPORE, Motion.RETURN, Layout.SINGLE), # Scent Trace
	"eos_011": Vector3i(Shape.PETAL, Motion.FOLD, Layout.SINGLE), # Gentle Hex
	"eos_017": Vector3i(Shape.RING, Motion.RETURN, Layout.SINGLE), # Echo Lock
	"eos_018": Vector3i(Shape.BLADE, Motion.SNAP, Layout.SINGLE), # Cut
	"eos_019": Vector3i(Shape.FLAME, Motion.RISE, Layout.SINGLE), # Fury Stance
	"eos_020": Vector3i(Shape.FANG, Motion.SWEEP, Layout.SINGLE), # Crescent Fang
	"eos_021": Vector3i(Shape.DROP, Motion.RETURN, Layout.SINGLE), # Shared Vitality
	"eos_024": Vector3i(Shape.STAR, Motion.SNAP, Layout.SINGLE), # Provocation
	"eos_025": Vector3i(Shape.RING, Motion.ORBIT, Layout.SINGLE), # Dream Echo
	"eos_026": Vector3i(Shape.NOTE, Motion.RISE, Layout.SINGLE), # Pure Chime
	"eos_027": Vector3i(Shape.NOTE, Motion.BURST, Layout.SINGLE), # Shatter Cry
	"eos_031": Vector3i(Shape.SEED, Motion.ORBIT, Layout.SINGLE), # Weather Ball
	"eos_034": Vector3i(Shape.NOTE, Motion.FALL, Layout.SINGLE), # Lullaby Note
	"eos_037": Vector3i(Shape.VEIL, Motion.FOLD, Layout.SINGLE), # Smoke Shroud
	"eos_039": Vector3i(Shape.PLATE, Motion.FAN, Layout.SINGLE), # Palm Flurry
	"eos_048": Vector3i(Shape.STAR, Motion.WAKE, Layout.SINGLE), # Trust Strike
	"eos_050": Vector3i(Shape.PLATE, Motion.FALL, Layout.SINGLE), # Titan Toss
	"eos_054": Vector3i(Shape.SPORE, Motion.RISE, Layout.SINGLE), # Scent Reveal
	"eos_055": Vector3i(Shape.BLADE, Motion.FOLD, Layout.SINGLE), # Hone Edge
	"eos_056": Vector3i(Shape.PLATE, Motion.ORBIT, Layout.SINGLE), # Echo Image
	"eos_058": Vector3i(Shape.PLATE, Motion.FOLD, Layout.SINGLE), # Firm Shell
	"eos_059": Vector3i(Shape.NEEDLE, Motion.CLOSE, Layout.SINGLE), # Nerve Seal
	"eos_060": Vector3i(Shape.BLADE, Motion.JET, Layout.SINGLE), # Razor Gale
	"eos_061": Vector3i(Shape.PLATE, Motion.RETURN, Layout.SINGLE), # Stored Retort
	"eos_066": Vector3i(Shape.RING, Motion.FOLD, Layout.SINGLE), # Equalizer
	"eos_067": Vector3i(Shape.PLATE, Motion.SWEEP, Layout.SINGLE), # Facade
	"eos_071": Vector3i(Shape.RIBBON, Motion.CLOSE, Layout.SINGLE), # Constrict
	"eos_074": Vector3i(Shape.NEEDLE, Motion.FOLD, Layout.SINGLE), # Battle Focus
	"eos_078": Vector3i(Shape.SPARK, Motion.SNAP, Layout.SINGLE), # Smellingsalt
	"eos_081": Vector3i(Shape.BLADE, Motion.SWEEP, Layout.SINGLE), # Slash
	"eos_085": Vector3i(Shape.SPARK, Motion.SKIP, Layout.PAIR), # Distracting Touch
	"eos_089": Vector3i(Shape.THORN, Motion.CLOSE, Layout.SINGLE), # Shadow Anchor
	"eos_096": Vector3i(Shape.BLADE, Motion.ROLL, Layout.ARCH), # Rapid Spin
	"eos_098": Vector3i(Shape.RING, Motion.RISE, Layout.SINGLE), # True Sight
	"eos_102": Vector3i(Shape.NOTE, Motion.RISE, Layout.PAIR), # Gathering Cry
	"eos_104": Vector3i(Shape.PLATE, Motion.CLOSE, Layout.SINGLE), # Last Stand
	"eos_106": Vector3i(Shape.FANG, Motion.FOLD, Layout.SINGLE), # Dread Glance
	"eos_112": Vector3i(Shape.NOTE, Motion.FAN, Layout.SINGLE), # Wake Chorus
	"eos_115": Vector3i(Shape.RING, Motion.CLOSE, Layout.SINGLE), # Echo Mind
	"eos_117": Vector3i(Shape.PETAL, Motion.RISE, Layout.SINGLE), # Renewal
	"eos_119": Vector3i(Shape.LEAF, Motion.ORBIT, Layout.SINGLE), # Terrain Invocation
	"eos_121": Vector3i(Shape.RIBBON, Motion.SNAP, Layout.SINGLE), # Flail
	"eos_122": Vector3i(Shape.RIBBON, Motion.SWEEP, Layout.SINGLE), # Tail Feint
	"eos_123": Vector3i(Shape.SPARK, Motion.BURST, Layout.SINGLE), # Burst Core
	"eos_125": Vector3i(Shape.RIBBON, Motion.SPIRAL, Layout.SINGLE), # Bind
	"eos_132": Vector3i(Shape.NEEDLE, Motion.WAKE, Layout.TRAIL), # Extremespeed
	"eos_134": Vector3i(Shape.PLATE, Motion.RISE, Layout.SINGLE), # Purity Ward
	"eos_138": Vector3i(Shape.RIBBON, Motion.JET, Layout.SINGLE), # Living Inscription
	"eos_139": Vector3i(Shape.PLATE, Motion.WAKE, Layout.SINGLE), # Headbutt
	"eos_140": Vector3i(Shape.BLADE, Motion.WAKE, Layout.TRAIL), # Double Edge
	"eos_145": Vector3i(Shape.STAR, Motion.FAN, Layout.TRAIL), # Swift
	"eos_148": Vector3i(Shape.PETAL, Motion.FOLD, Layout.PAIR), # Bloom Focus
	"eos_152": Vector3i(Shape.RING, Motion.JET, Layout.ARCH), # Sonic Pulse
	"eos_154": Vector3i(Shape.PLATE, Motion.JET, Layout.SINGLE), # Tackle
	"eos_155": Vector3i(Shape.STAR, Motion.BURST, Layout.SINGLE), # Nova Rupture
	"eos_160": Vector3i(Shape.DROP, Motion.FOLD, Layout.ARCH), # Store Vitality
	"eos_161": Vector3i(Shape.PLATE, Motion.FALL, Layout.PAIR), # Slam
	"eos_165": Vector3i(Shape.SEED, Motion.RETURN, Layout.SINGLE), # Vital Share
	"eos_166": Vector3i(Shape.SEED, Motion.FALL, Layout.SINGLE), # Egg Bomb
	"eos_168": Vector3i(Shape.SHARD, Motion.FAN, Layout.SINGLE), # Pebble Barrage
	"eos_169": Vector3i(Shape.RING, Motion.CLOSE, Layout.TRAIL), # Tiny Form
	"eos_171": Vector3i(Shape.NOTE, Motion.SPIRAL, Layout.SINGLE), # Discord Pulse
	"eos_173": Vector3i(Shape.PETAL, Motion.ORBIT, Layout.SINGLE), # Lunar Renewal
	"eos_176": Vector3i(Shape.THORN, Motion.JET, Layout.SINGLE), # Horn Attack
	"eos_177": Vector3i(Shape.NEEDLE, Motion.WAKE, Layout.PAIR), # Piercing Horn
	"eos_181": Vector3i(Shape.BLADE, Motion.ORBIT, Layout.SINGLE), # Blade Ritual
	"eos_183": Vector3i(Shape.PLATE, Motion.ROLL, Layout.SINGLE), # Element Shift
	"eos_184": Vector3i(Shape.PLATE, Motion.FOLD, Layout.PAIR), # Adaptive Shell
	"eos_185": Vector3i(Shape.STAR, Motion.RISE, Layout.PAIR), # United Spirit
	"eos_190": Vector3i(Shape.NEEDLE, Motion.SNAP, Layout.SINGLE), # Quick Attack
	"eos_191": Vector3i(Shape.PETAL, Motion.SPIRAL, Layout.SINGLE), # Bewilder Charm
	"eos_194": Vector3i(Shape.SHARD, Motion.CLOSE, Layout.SINGLE), # Stone Anchor
	"eos_195": Vector3i(Shape.NOTE, Motion.FAN, Layout.PAIR), # Rally Howl
	"eos_201": Vector3i(Shape.NEEDLE, Motion.FAN, Layout.SINGLE), # Spike Volley
	"eos_203": Vector3i(Shape.PLATE, Motion.WAKE, Layout.PAIR), # Take Down
	"eos_207": Vector3i(Shape.STAR, Motion.SPIRAL, Layout.SINGLE), # Tri Attack
	"eos_217": Vector3i(Shape.NOTE, Motion.FALL, Layout.PAIR), # Dread Growl
	"eos_218": Vector3i(Shape.DROP, Motion.RISE, Layout.SINGLE), # Quiet Recovery
	"eos_224": Vector3i(Shape.RING, Motion.CLOSE, Layout.PAIR), # Intense Gaze
	"eos_225": Vector3i(Shape.STAR, Motion.FALL, Layout.SINGLE), # Renewing Wish
	"eos_226": Vector3i(Shape.SPARK, Motion.SNAP, Layout.PAIR), # Fake Out
	"eos_227": Vector3i(Shape.VEIL, Motion.ORBIT, Layout.SINGLE), # Dream Invocation
	"eos_228": Vector3i(Shape.PLATE, Motion.SKIP, Layout.SINGLE), # Pay Day
	"eos_229": Vector3i(Shape.NOTE, Motion.RETURN, Layout.SINGLE), # Borrowed Echo
	"eos_235": Vector3i(Shape.PLATE, Motion.FALL, Layout.CROWN), # Body Slam
	"eos_236": Vector3i(Shape.DROP, Motion.CLOSE, Layout.SINGLE), # Consume Vitality
	"eos_237": Vector3i(Shape.FANG, Motion.ORBIT, Layout.SINGLE), # Hex Pact
	"eos_241": Vector3i(Shape.RING, Motion.BURST, Layout.CROWN), # Hyper Voice
	"eos_242": Vector3i(Shape.NEEDLE, Motion.JET, Layout.TRAIL), # Hyper Beam
	"eos_245": Vector3i(Shape.DROP, Motion.JET, Layout.SINGLE), # Spit Up
	"eos_247": Vector3i(Shape.BLADE, Motion.CLOSE, Layout.PAIR), # Final Shear
	"eos_248": Vector3i(Shape.FANG, Motion.CLOSE, Layout.SINGLE), # Vicegrip
	"eos_250": Vector3i(Shape.PLATE, Motion.SNAP, Layout.PAIR), # Pound
	"eos_252": Vector3i(Shape.RIBBON, Motion.RETURN, Layout.SINGLE), # Relay Step
	"eos_254": Vector3i(Shape.DROP, Motion.SKIP, Layout.SINGLE), # Bouncing Step
	"eos_257": Vector3i(Shape.NOTE, Motion.RISE, Layout.CROWN), # Feral Crescendo
	"eos_260": Vector3i(Shape.CLAW, Motion.SWEEP, Layout.SINGLE), # Scratch
	"eos_261": Vector3i(Shape.FANG, Motion.SNAP, Layout.SINGLE), # Hyper Fang
	"eos_263": Vector3i(Shape.STAR, Motion.FOLD, Layout.SINGLE), # Secret Power
	"eos_264": Vector3i(Shape.PLATE, Motion.SPIRAL, Layout.TRAIL), # Dizzy Punch
	"eos_268": Vector3i(Shape.NEEDLE, Motion.SWEEP, Layout.SINGLE), # Gale Thrust
	"eos_271": Vector3i(Shape.PLATE, Motion.FALL, Layout.TRAIL), # Stomp
	"eos_273": Vector3i(Shape.SPARK, Motion.FAN, Layout.ARCH), # Dazzle
	"eos_274": Vector3i(Shape.NOTE, Motion.ROLL, Layout.SINGLE), # Dizzy Waltz
	"eos_275": Vector3i(Shape.CLAW, Motion.CLOSE, Layout.SINGLE), # Crush Claw
	"eos_277": Vector3i(Shape.SEED, Motion.SKIP, Layout.SINGLE), # Mystery Parcel
	"eos_281": Vector3i(Shape.RING, Motion.FOLD, Layout.PAIR), # Petrifying Gaze
	"eos_282": Vector3i(Shape.VEIL, Motion.ROLL, Layout.SINGLE), # Wild Guise
	"eos_284": Vector3i(Shape.RING, Motion.FAN, Layout.SINGLE), # Thunderous Roar
	"eos_286": Vector3i(Shape.VEIL, Motion.RISE, Layout.SINGLE), # Terrain Mantle
	"eos_287": Vector3i(Shape.RIBBON, Motion.RETURN, Layout.PAIR), # Covet
	"eos_293": Vector3i(Shape.NOTE, Motion.FOLD, Layout.SINGLE), # Final Refrain
	"eos_294": Vector3i(Shape.RIBBON, Motion.SPIRAL, Layout.PAIR), # Binding Coil
	"eos_301": Vector3i(Shape.PLATE, Motion.ORBIT, Layout.PAIR), # Aegis
	"eos_302": Vector3i(Shape.RING, Motion.ROLL, Layout.SINGLE), # Curl Guard
	"eos_304": Vector3i(Shape.VEIL, Motion.SKIP, Layout.SINGLE), # False Target
	"eos_311": Vector3i(Shape.THORN, Motion.FAN, Layout.SINGLE), # Frenzy Thrust
	"eos_312": Vector3i(Shape.CLAW, Motion.FAN, Layout.SINGLE), # Raking Flurry
	"eos_314": Vector3i(Shape.BLADE, Motion.FOLD, Layout.PAIR), # False Swipe
	"eos_315": Vector3i(Shape.STAR, Motion.FAN, Layout.PAIR), # Spirit Reveal
	"eos_318": Vector3i(Shape.RING, Motion.RISE, Layout.PAIR), # Nourishing Wave
	"eos_321": Vector3i(Shape.BLADE, Motion.SWEEP, Layout.PAIR), # Mega Kick
	"eos_322": Vector3i(Shape.PLATE, Motion.SNAP, Layout.CROWN), # Mega Punch
	"eos_324": Vector3i(Shape.SPARK, Motion.JET, Layout.SINGLE), # Hidden Spark
	"eos_326": Vector3i(Shape.PETAL, Motion.SKIP, Layout.SINGLE), # Heart Glance
	"eos_327": Vector3i(Shape.PLATE, Motion.RETURN, Layout.PAIR), # Echo Strike
	"eos_328": Vector3i(Shape.FLAME, Motion.SNAP, Layout.SINGLE), # Rebel Strike
	"eos_330": Vector3i(Shape.STAR, Motion.ROLL, Layout.SINGLE), # Chance Invocation
	"eos_337": Vector3i(Shape.RIBBON, Motion.RISE, Layout.SINGLE), # Script Renewal
	"eos_339": Vector3i(Shape.DROP, Motion.FAN, Layout.SINGLE), # Cleanse
	"eos_347": Vector3i(Shape.STAR, Motion.FAN, Layout.CROWN), # Comet Flurry
	"eos_348": Vector3i(Shape.PLATE, Motion.WAKE, Layout.CROWN), # Armored Charge
	"eos_349": Vector3i(Shape.RING, Motion.CLOSE, Layout.CROWN), # Target Lock
	"eos_352": Vector3i(Shape.CLAW, Motion.SNAP, Layout.TRAIL), # Struggle
	"eos_360": Vector3i(Shape.BLADE, Motion.FAN, Layout.SINGLE), # Crescent Sweep
	"eos_394": Vector3i(Shape.BLADE, Motion.JET, Layout.PAIR), # Vacuum Arc
	"eos_447": Vector3i(Shape.NOTE, Motion.ORBIT, Layout.SINGLE), # Fortune Chant
	"eos_455": Vector3i(Shape.STAR, Motion.WAKE, Layout.CROWN), # Giga Impact
	"eos_457": Vector3i(Shape.STAR, Motion.FOLD, Layout.PAIR), # Last Reserve
	"eos_465": Vector3i(Shape.NOTE, Motion.SKIP, Layout.SINGLE), # First Echo
	"eos_471": Vector3i(Shape.SEED, Motion.JET, Layout.SINGLE), # Natural Gift
	"eos_474": Vector3i(Shape.RIBBON, Motion.FOLD, Layout.SINGLE), # Wring Out
	"eos_487": Vector3i(Shape.PLATE, Motion.FAN, Layout.PAIR), # Twin Strike
	"eos_492": Vector3i(Shape.NEEDLE, Motion.SNAP, Layout.PAIR), # Pressure Point
	"eos_497": Vector3i(Shape.STAR, Motion.BURST, Layout.PAIR), # Last Resort
	"eos_505": Vector3i(Shape.FANG, Motion.CLOSE, Layout.PAIR), # Crush Grip
	"eos_516": Vector3i(Shape.BLADE, Motion.SKIP, Layout.SINGLE), # Feint
	"eos_525": Vector3i(Shape.NOTE, Motion.RETURN, Layout.PAIR), # Echo Casting
	"eos_534": Vector3i(Shape.PETAL, Motion.CLOSE, Layout.PAIR), # Charming Gaze
	"eos_541": Vector3i(Shape.CLAW, Motion.RISE, Layout.SINGLE), # Rock Climb
	"lib_normal_1": Vector3i(Shape.RIBBON, Motion.WAKE, Layout.SINGLE), # Tackle Rush
	"lib_normal_2": Vector3i(Shape.RING, Motion.FALL, Layout.SINGLE), # Echo Slam
	"lib_normal_3": Vector3i(Shape.RING, Motion.JET, Layout.TRAIL), # Sonic Ray
}

# Map the moving material to pitch (Hz), pitch sweep, articulation pulses
# and transient weight. The elemental voice remains underneath this gesture.
static func voice(id: String, base: Vector4) -> Vector4:
	if not MOVES.has(id): return base
	var score: Vector3i = MOVES[id]
	var resonance := base.x
	var edge := base.w
	match score.x:
		Shape.BLADE, Shape.NEEDLE, Shape.CLAW: resonance = 1020.0; edge = 0.80
		Shape.BOLT, Shape.SPARK: resonance = 1420.0; edge = 0.72
		Shape.FANG, Shape.THORN: resonance = 290.0; edge = 0.92
		Shape.PLATE, Shape.SHARD: resonance = 155.0; edge = 0.83
		Shape.DROP, Shape.SEED, Shape.SPORE: resonance = 480.0; edge = 0.33
		Shape.FEATHER, Shape.LEAF, Shape.PETAL, Shape.VEIL: resonance = 730.0; edge = 0.25
		Shape.RING, Shape.NOTE, Shape.STAR: resonance = 840.0; edge = 0.17
		Shape.FLAME, Shape.RIBBON: resonance = 225.0; edge = 0.52
	var pitch := lerpf(base.x,resonance,0.34)
	var sweep := base.y
	match score.y:
		Motion.RISE, Motion.FOLD, Motion.CLOSE: sweep = pitch*0.83
		Motion.FALL, Motion.BURST, Motion.SNAP: sweep = -pitch*0.59
		Motion.SWEEP, Motion.SKIP, Motion.RETURN: sweep = -pitch*0.36
		Motion.JET, Motion.FAN, Motion.WAKE: sweep = pitch*0.24
	var pulses := 1.0
	match score.y:
		Motion.ORBIT, Motion.ROLL, Motion.SPIRAL: pulses = 4.0
		Motion.PULSE, Motion.SKIP: pulses = 3.0
		Motion.RETURN, Motion.FOLD: pulses = 2.0
	match score.z:
		Layout.PAIR: pulses += 1.0
		Layout.TRAIL: pulses += 1.5
		Layout.CROWN: pulses += 2.0
		Layout.ARCH: pulses += 0.5
	return Vector4(pitch,clampf(lerpf(base.y,sweep,0.48),32.0-pitch,1450.0),lerpf(base.z,pulses,0.55),lerpf(base.w,edge,0.42))
