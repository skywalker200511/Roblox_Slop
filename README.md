# Roblox_Slop — Arcade Football Test Sandbox

Playable single-player Roblox arcade football game built with Rojo and Luau. Features a close Roblox third-person / first-person mouse-look camera, explicit player possession at the leading foot, mouse-aimed normal and curve shots with an opaque white trajectory tracer, bright cartoon-sports visuals, procedural animations for every action, tackling/recovery reactions, and a test goalkeeper.

## Project Structure

```text
Roblox_Slop/
├── default.project.json
├── .gitignore
├── README.md
└── src/
    ├── shared/
    │   ├── Config.luau              # Balanced stud proportions, camera, movement, possession & shot tuning
    │   ├── ShotPhysics.luau         # Shared mouse-aim shot launch & trajectory sampler (server + tracer)
    │   ├── InputConfig.luau         # Centralized keyboard/mouse/gamepad-ready action bindings
    │   └── ProceduralAnimator.luau  # 60Hz Motor6D procedural animation engine (Player + GK)
    ├── server/
    │   ├── init.server.luau         # Authoritative bootstrap, remotes & main loop
    │   ├── PitchBuilder.luau        # Bright sunny cartoon-sports pitch, markings, goals & rounded stadium
    │   ├── CharacterBuilder.luau    # Rounded ~7.0-stud athletic footballer & goalkeeper rigs + foot VFX
    │   ├── BallController.luau      # Explicit possession, leading-foot control, Magnus curve & kicks
    │   ├── GoalkeeperController.luau# Test goalkeeper dives, saves/dispossession & long-ball clearance
    │   └── GoalManager.luau         # Strict full-cross goal detection, score lock, VFX & kickoff reset
    └── client/
        ├── init.client.luau         # Client bootstrap & 60Hz animation driver
        ├── CameraController.luau    # Close third-person & first-person mouse-look camera + anti-clipping
        ├── PlayerController.luau    # Movement, stamina, mouse-aim shots, white trajectory tracer & tackles
        └── HUDController.luau       # Aim reticle, scoreboard, banners, possession/meters & control guide
```

## Controls

| Action | Default Binding | Notes |
| :--- | :--- | :--- |
| Move & Dribble | `W A S D` | Camera-relative smooth movement; automatic possession at leading foot |
| Sprint | `Shift` | Uses stamina with brief exhaustion cooldown |
| Aimed Shot / Volley / Bicycle Kick | `LMB` (Hold) | Follows mouse-look direction; displays solid white trajectory tracer while held |
| Curve Shot | `RMB` or `E` (Hold) | Uses same mouse-look aim + visible Magnus bend (`A`/`D` steers bend) |
| Rainbow Flick | `R` | Releases possession and lifts ball up & over to set up aerials |
| Standing Tackle / Poke | `F` | Quick forward foot poke with grass flecks; missed tackles never drop own ball |
| Slide Tackle | `C` | Low turf slide with grass flecks → fall/dust → stand-up recovery |
| Test Launch & Recovery | `X` | Safe arcade knockback → airborne → land roll/dust → stand-up |
| Goalkeeper Dive Left / Right | `1` / `Left`, `2` / `Right` | Keeper dives across the 34-stud goal and blocks/dispossesses shots |
| Goalkeeper Long Ball / Clear | `3` / `Up` | Keeper punts ball deep upfield |
| Reset Ball & Kickoff | `T` | Resets ball, player, keeper, possession, and camera |
| Switch Camera View | `V` or `Scroll Wheel` | Switches smoothly between Close Third-Person and First-Person |
| Lock / Free Mouse | `Tab` | Unlocks or re-locks mouse-look cursor |
| Toggle Control Guide | `H` | Shows/hides the on-screen control guide |

## Running in Roblox Studio

```bash
git pull
rojo serve
```

Connect with the **Rojo** plugin in Roblox Studio (or run `rojo build -o "Roblox_Slop.rbxlx"` and open it), then press **Play**.
