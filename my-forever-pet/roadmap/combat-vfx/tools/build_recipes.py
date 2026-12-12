"""Compile visual recipes from the exported real catalog; never write gameplay data."""
import argparse,json,hashlib,re
from pathlib import Path
ROOT=Path(__file__).resolve().parents[3]
REFERENCE={'eos_053':'furnace_breath','eos_308':'pressure_crown','eos_129':'sky_splinter','eos_182':'briar_lash','eos_028':'quarry_comet','eos_234':'thought_prism'}
HERO={'eos_345':'ice_beam','eos_484':'earth_power','eos_280':'sludge_bomb','eos_442':'air_slash','eos_321':'mega_kick','eos_090':'cross_chop','eos_470':'x_scissor','eos_127':'shadow_ball','eos_538':'draco_meteor','eos_062':'crunch','eos_001':'iron_tail','lunar_dust':'lunar_dust'}
PALETTES={'normal':['#d9bd8e','#fff0c4'],'fire':['#ed682c','#ffe3a0'],'water':['#258fbc','#c9faff'],'electric':['#9c8dd9','#fff6b5'],'grass':['#518e4b','#c4eb8e'],'ice':['#72b7dd','#defbff'],'fighting':['#b76b54','#ffdfb0'],'poison':['#7f468f','#c39dce'],'ground':['#8c6c50','#dab58b'],'flying':['#96bbcd','#ecffff'],'psychic':['#a276c8','#ecd6ff'],'bug':['#718c4e','#e2eeb7'],'rock':['#86715d','#d8bf9d'],'ghost':['#776d9e','#d6daf1'],'dragon':['#9b7ec5','#efd2ed'],'dark':['#3d3452','#a79ac4'],'steel':['#91a6b1','#edf8fa'],'fairy':['#dfa8c5','#ffe8dc']}
# Explicit silhouettes for moves whose names, categories or modes are ambiguous.
FORMS_BY_ID = {
 'abyss_grasp':'bind', 'alt_abyss_colossus':'cloud', 'alt_anemoneye':'cloud',
 'alt_astro_golem':'volley', 'alt_leafwisp':'volley', 'alt_lunamoth':'wave',
 'alt_marrowray':'thorn', 'alt_mossmite':'volley', 'alt_shellguard':'roll',
 'alt_sporeling':'slam', 'alt_starlit_pup':'orb', 'antler_arc':'slash',
 'comet_drop':'slam', 'electric_lash':'lash', 'lib_bug_3':'cloud',
 'lib_dark_2':'vortex', 'lib_electric_2':'beam', 'lib_fairy_2':'vortex',
 'lib_flying_3':'vortex', 'lib_ghost_2':'lash', 'lib_ghost_3':'cloud',
 'lib_poison_3':'cloud', 'lib_psychic_1':'thorn', 'lib_psychic_3':'vortex',
 'lib_steel_3':'volley', 'orbit_lash':'lash', 'rolling_moss':'roll',
 'shell_impact':'slam', 'spiral_current':'vortex',
 'alt_grovetitan':'lash', 'alt_jellymancer':'lash', 'alt_voidspider':'thorn',
 'double_pincer':'bite', 'lib_dragon_2':'beam', 'lib_flying_1':'thorn',
 'lib_flying_2':'slash', 'lib_rock_1':'orb', 'lib_steel_1':'slash',
 'lib_fighting_2':'kick', 'lib_poison_1':'orb', 'jelly_pulse':'wave',
 'eos_013':'beam', 'eos_020':'bite', 'eos_021':'swap', 'eos_022':'seal',
 'eos_029':'eruption', 'eos_032':'vortex', 'eos_056':'copy', 'eos_059':'seal',
 'eos_060':'slash', 'eos_064':'beam', 'eos_089':'bind', 'eos_095':'boost',
 'eos_108':'wave', 'eos_115':'copy', 'eos_120':'lash', 'eos_136':'punch',
 'eos_140':'dash', 'eos_144':'wave', 'eos_166':'orb', 'eos_179':'slash',
 'eos_194':'bind', 'eos_201':'volley', 'eos_207':'volley', 'eos_210':'kick',
 'eos_213':'orb', 'eos_224':'gaze', 'eos_228':'orb', 'eos_229':'copy',
 'eos_247':'slash', 'eos_251':'volley', 'eos_252':'swap', 'eos_253':'vortex',
 'eos_266':'seal', 'eos_268':'wave', 'eos_269':'teleport', 'eos_274':'vortex',
 'eos_304':'copy', 'eos_313':'bind', 'eos_326':'gaze', 'eos_327':'copy',
 'eos_334':'swap', 'eos_337':'copy', 'eos_339':'cleanse', 'eos_348':'dash',
 'eos_360':'slash', 'eos_434':'heal', 'eos_435':'slash', 'eos_444':'boost',
 'eos_447':'shield', 'eos_448':'swap', 'eos_450':'seal', 'eos_451':'dash',
 'eos_453':'orb', 'eos_459':'slash', 'eos_460':'volley', 'eos_462':'thorn',
 'eos_465':'copy', 'eos_466':'seal', 'eos_474':'bind', 'eos_477':'slash',
 'eos_483':'sleep', 'eos_485':'orb', 'eos_486':'orb', 'eos_489':'beam',
 'eos_490':'thorn', 'eos_521':'wave', 'eos_523':'orb', 'eos_525':'copy',
}
def contains(s,words):return any(x in s for x in words)
def form(row):
 m=row['record'];role=row['profile']['role'];name=m['name'].lower();family=m['type'];s=role+' '+name
 if row['id'] in HERO:return 'hero'
 if row['id'] in REFERENCE:return 'reference'
 if row['id'] in FORMS_BY_ID:return FORMS_BY_ID[row['id']]
 if role in ['status_splash']:return 'splash'
 if role=='support_lock':return 'focus'
 if role=='support_drum':return 'drum'
 if contains(s,['teleport','phase step','baton','relay step']):return 'teleport'
 if contains(s,['song','sing','lullaby','whistle','chatter','bell','chime','perish','chorus']):return 'song'
 if contains(s,['yawn','lovely','sleep','hypnosis','dream gaze']) and m['category']=='status':return 'sleep'
 if contains(s,['roar','growl','screech','sound','sonic','voice','up roar','up roar','echo','howl','buzz','whirl']):return 'sound'
 if m.get('weather_set') or contains(s,['rain ritual','sun ritual','frostfall','dune storm']):return 'weather'
 if m.get('heal_fraction') or contains(s,['renewal','heal','rest','recover','wish','synthesis','swallow','roost','milk','slack','support_sun','support_moon']):return 'heal'
 if m.get('drain_fraction') or contains(s,['drain','absorb','leech','grass_mega','grass_giga','dream eater']):return 'drain'
 if m['category']=='status' and m.get('stat_changes'):
  changes=m['stat_changes'];values=list(changes.values()) if isinstance(changes,dict) else []
  return 'boost' if values and all(isinstance(v,(int,float)) and v>=0 for v in values) else 'mark'
 if m.get('shield_kind') or contains(s,['barrier','screen','reflect','defend','safeguard','protect','aegis','shell retreat','defense','armor','guard','harden','veil','detect']):return 'shield'
 if contains(s,['web','string','silk','snare','wrap','bind','constrict','clamp','grip','vice','knot']):return 'bind'
 if contains(s,['trap','spikes','crags','thorn tile','venom tile']):return 'trap'
 if contains(s,['exchange','transfer','swap','shift','switch','psi_powertrick']):return 'swap'
 if contains(s,['copy','mimic','metronome','assist','sketch','transform','role','convert','nature invocation','status_nature','camo','recycle']):return 'copy'
 if contains(s,['gaze','glare','leer','eye','foresight','sight','reveal','odor','scent','mind','kinesis','imprison','seal','lock','block','disable']):
  return 'gaze' if contains(s,['gaze','glare','leer','eye','sight','reveal','odor','scent','foresight']) else 'mark'
 if family in ['poison','grass'] and contains(s,['smog','gas','pollen','powder','spore','aroma','puff']):return 'cloud'
 if m['category']=='status':
  if m.get('stat_changes') or role.startswith('support_') or contains(s,['focus','charge','growth','dance','rhythm','agility','calm','bulk','plot','polish','lift','boost','meditate']):return 'boost'
  if contains(s,['powder','pollen','spore','mist','haze','gas','smog','smoke','dust','tears']):return 'cloud'
  return 'mark'
 if contains(s,['kick','stomp']):return 'kick'
 if contains(s,['punch','fist','palm','slap','thrust','fight_mach','fight_dynamic','fight_counter','fight_vital']):return 'punch'
 if contains(s,['fang','bite','chomp','crunch','mandible','lick']):return 'bite'
 if contains(s,['claw','scratch','swipe','rake']):return 'claw'
 if contains(s,['cut','slash','blade','chop','scissor','wing attack','steel_wing','fin slice','wide','vacuum']):return 'slash'
 if contains(s,['horn','tusk','peck','drill','jab','sting','spear','needle','spike volley']):return 'thorn'
 if contains(s,['toss','throw','fling','club','bone','hammer','tusk','smash','slam','headbutt','iron head','strength']):return 'slam'
 if contains(s,['roll','tumble','wheel','gyro','spin']) and family not in ['water','psychic']:return 'roll'
 if contains(s,['rush','tackle','charge','quick','extreme','giga impact','takedown','take down','faint','feint','pounce','brave','jump','bounce','dive','fly','dig','skull','turn','body slam','facade','flail','flurry','thrash','struggle','rock climb']):return 'dash'
 if contains(s,['vortex','whirlpool','twister','tomb','magma','fire_spin','cyclone','root','frenzy plant','fissure','quake','magnitude','earth_power','eruption','rock_slide','rock_edge','avalanche']):return 'eruption' if contains(s,['root','frenzy plant','fissure','quake','magnitude','earth_power','eruption','rock_slide','rock_edge','avalanche']) else 'vortex'
 if contains(s,['beam','ray','lance','breath','cannon','pump','spout','flame','luster','solar','psychic','sacred','aeroblast','air_blast','jet']):return 'beam'
 if contains(s,['surf','wave','fall','blastburn','heatwave','blizzard','powder snow','silver wind','icy wind','gust','wind','water_mud','room','plume','discharge','pulse','verdict','sacred','overheat','explosion','self','nova rupture','burst core']):return 'wave'
 if contains(s,['seed','bullet','barrage','volley','barrage','pin','star','swift','bubblebeam']):return 'volley'
 if role in ['contact','normal_salt','normal_return','normal_frustration','normal_endeavor','normal_bide','normal_feint','normal_fake','normal_last']:return 'punch'
 if role=='lash' or contains(s,['whip','vine','tail']):return 'lash'
 return 'punch' if m['category']=='physical' else 'orb'
def compile_rows(rows):
 if len(rows)!=589:raise ValueError('expected complete 589-move runtime export')
 result={}
 for row in rows:
  m=row['record'];id=row['id'];role=row['profile']['role'];kind=form(row)
  seed=int(hashlib.sha256(id.encode()).hexdigest()[:8],16)%10007
  motif=role.split('_',1)[-1]
  tier=0.85+min(0.6,max(0,m.get('power',0))/60.0)
  result[id]={'family':m['type'],'design':REFERENCE.get(id,HERO.get(id,role+'_'+id)),
   'form':kind,'role':role,'motif':motif,'name':m['name'],'category':m['category'],
   'pattern':m['pattern'],'mode':str(row['profile'].get('mode',m.get('mode',''))),'seed':seed,'scale':round(tier,3),'count':2+seed%3,
   'palette':PALETTES[m['type']],'hero':HERO.get(id,''),'reference':id in REFERENCE,
   'status':m.get('inflict_status',''),'weather':m.get('weather_set',''),
   'drain':bool(m.get('drain_fraction')),'healing':bool(m.get('heal_fraction')),
   'multi':int(m.get('hit_max',m.get('reference_strikes',1)))>1}
 return result
if __name__=='__main__':
 ap=argparse.ArgumentParser();ap.add_argument('profiles',type=Path)
 scope=ap.add_mutually_exclusive_group();scope.add_argument('--all',action='store_true',help='Full catalog (the default)');scope.add_argument('--representatives-only',action='store_true',help='Explicit development-only 18-move subset')
 args=ap.parse_args()
 recipes=compile_rows(json.loads(args.profiles.read_text()))
 active={k:v for k,v in recipes.items() if k in REFERENCE or k in HERO} if args.representatives_only else recipes
 output=ROOT/'godot-arcade/combat_vfx_recipes.gd'
 output.write_text('extends RefCounted\n# Generated visual-only recipes. Source: roadmap/combat-vfx/tools/build_recipes.py.\nconst MOVES: Dictionary = '+json.dumps(active,ensure_ascii=False,indent=2)+'\n')
 (Path(__file__).parents[1]/'planned-recipes.json').write_text(json.dumps(recipes,ensure_ascii=False,indent=2)+'\n')
 from collections import Counter
 print('VFX_RECIPES active=',len(active),'planned=',len(recipes),'forms=',dict(Counter(x['form'] for x in recipes.values())))
