# Roblox_Slop — Arcade Football Test Sandbox

Playable single-player Roblox arcade football game built with Rojo and Luau. Features a close third-person / first-person mouse-look camera, zero-lag leading-foot possession, a classic 32-panel football, `Q`/`E` curve toggles with a subtle accurate trajectory guide, mellow daylight visuals, enclosed stadium stands with 2D fans and outside scenery, connected athletic character rigs, a practice tackle opponent, and a test goalkeeper.

## Project Structure

```text
Roblox_Slop/
├── default.project.json
├── .gitignore
├── README.md
└── src/
    ├── shared/
    │   ├── Config.luau              # Balanced stud proportions, camera, movement, possession & shot tuning
    │   ├── ShotPhysics.luau         # Exact shared shot launch & aerodynamic trajectory integrator
    │   ├── InputConfig.luau         # Centralized keyboard/mouse/gamepad-ready action bindings
    │   └── ProceduralAnimator.luau  # 60Hz Motor6D procedural animation engine (Player, GK & Opponent)
    ├── server/
    │   ├── init.server.luau         # Authoritative bootstrap, remotes & main loop
    │   ├── PitchBuilder.luau        # Mellow daylight stadium, markings, goals, 2D fans & outside skyline
    │   ├── CharacterBuilder.luau    # Connected ~6.8-stud athletic rigs (Player, Goalkeeper, Opponent)
    │   ├── BallController.luau      # 32-panel ball, zero-lag possession handoff, Magnus curve & kicks
    │   ├── GoalkeeperController.luau# Test goalkeeper dives, saves & long-ball clearance
    │   ├── OpponentController.luau  # Practice tackle dummy with reliable fall/launch & recovery
    │   └── GoalManager.luau         # Strict full-cross goal detection, score lock, VFX & kickoff reset
    └── client/
        ├── init.client.luau         # Client bootstrap & 60Hz animation driver
        ├── CameraController.luau    # Close third-person & first-person mouse-look camera + anti-clipping
        ├── PlayerController.luau    # Movement, foot-attached possession, Q/E curve, subtle tracer & tackles
        └── HUDController.luau       # Reticle, scoreboard, Curve: Off/Left/Right indicator & control guide
```

## Controls

| Action | Default Binding | Notes |
| :--- | :--- | :--- |
| Move & Dribble | `W A S D` | Camera-relative movement; ball stays tightly beside leading foot on possession |
| Sprint | `Shift` | Uses stamina with brief exhaustion cooldown |
| Shoot / Volley / Bicycle Kick | `LMB` (Hold) | Fires along mouse-look aim; curves only if Left/Right curve is toggled on |
| Toggle Left Curve | `Q` | Toggles `Curve: Left` / `Curve: Off` (does not shoot) |
| Toggle Right Curve | `E` | Toggles `Curve: Right` / `Curve: Off` (does not shoot) |
| Rainbow Flick | `R` | Lifts ball up & over to set up aerial volleys and bicycle kicks |
| Standing Tackle / Poke | `F` | Quick forward lunge; knocks loose balls or trips the practice opponent |
| Slide Tackle | `C` | Low turf slide; launches the practice opponent or deflects loose balls |
| Test Launch & Recovery | `X` | Triggers safe arcade knockback → land roll → stand-up |
| Goalkeeper Dive Left / Right | `1` / `Left`, `2` / `Right` | Keeper dives across goal and blocks/dispossesses shots |
| Goalkeeper Long Ball / Clear | `3` / `Up` | Keeper punts ball deep upfield |
| Reset Ball & Kickoff | `T` | Resets ball, player, keeper, opponent, curve toggle, and camera |
| Switch Camera View | `V` or `Scroll Wheel` | Switches smoothly between Close Third-Person and First-Person |
| Lock / Free Mouse | `Tab` | Unlocks or re-locks mouse-look cursor |
| Toggle Control Guide | `H` | Shows/hides the on-screen control guide |

## Running in Roblox Studio

```bash
git pull
rojo serve
```

Connect with the **Rojo** plugin in Roblox Studio (or run `rojo build -o "Roblox_Slop.rbxlx"` and open it), then press **Play**.
