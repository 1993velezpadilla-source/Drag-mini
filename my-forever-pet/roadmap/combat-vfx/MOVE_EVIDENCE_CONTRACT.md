# A45.1 — Move behavior and cinematic evidence contract

## Verified export baseline
On 2026-12-01, both catalog.json and resolved-runtime-profiles.json were read directly from this branch. A read-only JavaScript check of their contents found:
- 589 unique IDs in each, no missing IDs.
- 251 physical, 161 special, 177 status.
- 24 room, 1 floor, 89 line, 229 front, 65 corner_front, 36 radius, 21 fan, 13 corner, 4 cross, 107 self.
- 477 records with EoS reference IDs; 112 without.
- 557 generic condition strings; 23 records with a reference strike count other than one.
- No discrepancies in category/family, record/profile pattern, reach or normalized timing checks.
- No independently verified reference animations or new runtime/art certifications in this audit.

Run tools/audit_move_evidence.py to regenerate a per-move review queue. The Python script itself has not yet been run in CI; equivalent checks were performed against the fetched JSON.

## Independent reference sources (not imported assets)
- Explorers of Sky debug symbols: https://github.com/UsernameFodder/pmdsky-debug
- SkyTemple animation tables: https://wiki.skytemple.org/index.php/Animation_Tables
- SkyTemple effect index: https://wiki.skytemple.org/index.php/List_of_Effect_Animations
- EoS mechanics: https://mysterydungeonwiki.com/wiki/Explorers_of_Sky:List_of_Moves
- Darkness mechanics: https://mysterydungeonwiki.com/wiki/Explorers_TD:Move
- DX mechanics: https://mysterydungeonwiki.com/wiki/Rescue_Team_DX:List_of_Moves
- DX research tooling: https://github.com/tech-ticks/DreamNexus
- Damage research: https://gamefaqs.gamespot.com/ds/955859-pokemon-mystery-dungeon-explorers-of-sky/faqs/75112/damage-mechanics-guide

DS and Switch titles are not APKs. Only authorized local research inputs; no copied commercial executable, textures, audio, or animation assets in the product. REA portable execution and game-binary analysis are not verified in this session. Record tool version, platform, input hash, source version and actual observations before attributing anything to REA. Keep source behavior separate by game/version and Kindria balancing decisions; do not assume exact equivalence.

## Original choreography contract
Each ID must carry source evidence or an explicit pending marker. Separate simulation charge/recovery turns from cosmetic windup/recovery seconds. The authoritative gameplay ledger determines affected entities, hit/miss, immunity, strike order, damage/status and cancellation; the VFX layer cannot change those results. No category alone implies contact or projectile behavior.

For each move record: physical/special/status; power, PP, accuracy stages, crit, target shape and team policy, corner and wall rules, condition, secondary effects and probabilities, stat stage and damage rules, strike/charge/recovery behavior; caster pose and socket, anticipation, release, travel if appropriate, impact(s), recovery, audio events and environment reactions. Timings must be observed or explicitly authored, not invented as original-game measurements.

## First review cases (Kindria design, not reference animation extraction)
| ID | Current scope | Proposed visual behavior |
| --- | --- | --- |
| eos_262 Ember | corner_front, reach 1 | mouth/head spark, small traveling flame, contact burst, embers; no oversized explosion |
| eos_064 Thunder | front, reach 1 | localized descending branched bolt at resolved target, brief ground light and thunder tail |
| eos_521 Discharge | room | room-wide electrical field, branches from above at affected targets, distributed light, per-target hit or miss cue |
| eos_230 Heat Wave | room | broad advancing heat front across the valid room footprint, distortion, individual impact cues |
| eos_219 Surf | front, reach 1 | directional sculpted water crest, foam and ground splash constrained to current gameplay scope |

DX Ember has a different range from EoS; preserve current Kindria behavior until explicitly approved. Do not infer a room-wide attack from a move name: current Thunder is front-only; Discharge is room-wide. Room and floor choreography must be visible across the applicable footprint without implying damage on excluded entities. Offscreen effects must respect camera visibility and not disclose hidden enemies.

## Certification fixtures
- Eight directions, front/corner cases, wall/line obstruction, empty cast, corridor vs room, multiple enemies and excluded allies, room/floor bounds.
- One strike, multiple strikes, miss, immune, status-only, cancellation, charge and recovery turns; gameplay ledger unchanged when VFX disabled.
- Compare startup/release/impact/recovery capture and sound markers; no early hit sounds or duplicate damage.
- Capture in all three biomes, portrait gameplay camera, day/night; pixel-art Moxies stay sprites. Original shaders, geometry, sound sources and license records.
- Art approval only after actual visual/audio review; physical Android performance remains pending until measured.
