<!-- PROTOTYPE - NOT FOR PRODUCTION -->
# EMBERWALL — Tường Lửa (concept prototype, Godot 4.7.2)

## Hypothesis
Shooting a sea of zombies from a city wall, with turrets and real destruction, stays
satisfying for 10 waves. We know it is true if the player plays through to wave 5+ and
wants more.

## How to run
1. Install **Godot 4.7.2 Standard** (not the .NET build) from godotengine.org.
2. Open Godot → Import → pick `prototypes/emberwall-concept/project.godot`.
3. Press **F5**.

Everything is procedural (meshes, shaders, synthesized sound); there are no asset files.

### Controls
Mouse aim · A/D or cursor at screen edge: slide the view · LMB heavy machine gun (overheats) · RMB grenade launcher · Space napalm moat ·
Q artillery (when the meter is full) · R emergency repair of the weakest segment · B armory (between waves) ·
between waves: click a glowing ring on the wall to build/upgrade turrets · Esc pause.

### Test hooks (after `--` on the command line)
`--wave=N --turrets --up --autofire --fast --cam=x,y,z,lx,ly,lz --shots=dir
--shot_times=a,b --quit_at=T --openbuild --armory --pan=X --dawn=T`

## Status
In progress — built and checked on a software renderer only (lavapipe, ~1–2 fps). Not yet
played in real time; audio not yet heard.

## Findings so far
- Horde of 400–600 animated zombies renders via MultiMesh + GPU particle pools; script cost
  ~22 ms/frame at 390 alive on the slow container CPU (expect far less on a desktop).
- Turrets alone barely hold wave 5; the player's guns are needed from wave 3 on.
- Playtest 1 (user): aiming was bad (~2/10 hits) and zombies at the wall foot were hidden
  behind the wall. Fixed: cylinder hitboxes +0.3 m, aim assist snaps to the zombie within
  34 px of the cursor (re-checked every bullet), spread 1.1° -> 0.3° (0.6° hot), camera
  raised, and an x-ray silhouette pass shows zombies hidden behind the wall near its foot.
  Test bot with ±14 px cursor slop: 155/155 locked shots hit.
- Aim assist makes early waves much easier; rebalance when the upgrade tree lands.
- Playtest 2 (user): "more fun now". Problems: zombies at the far ends of the wall were off
  screen, money piled up with nothing to buy (turrets maxed by night 4), only 4 slots visible,
  player gun not upgradeable, view jerked when aim assist snapped. Fixed: view slides along
  the wall (cursor at screen edge or A/D), no longer follows the aim point; red arrows with a
  count for wall attackers off screen; the last 10 zombies of a wave get markers and
  see-through silhouettes; 10 turret pads; turrets go to level 5; Armory (B) with 8 player
  upgrades (MG damage/rate/cooling/pierce, grenade ammo/damage, napalm, artillery).
- Open: real-time feel, audio mix, difficulty curve waves 6–10.

Evidence screenshots: `production/qa/evidence/emberwall/`.
