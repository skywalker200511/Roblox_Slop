# Roblox_Slop — Arcade Football Test Sandbox

Playable single-player Roblox arcade football game built with Rojo and Luau. Focuses on responsive football movement, readable ball physics (including Magnus curve), procedural animations for every action, tackling/recovery reactions, and a test goalkeeper.

## Project Structure

```text
Roblox_Slop/
├── default.project.json
├── .gitignore
├── README.md
└── src/
    ├── shared/
    │   ├── Config.luau              # Tunable pitch, movement, shot, curve, tackle & GK values
    │   ├── InputConfig.luau         # Centralized keyboard/mouse/gamepad-ready action bindings
    │   └── ProceduralAnimator.luau  # 60Hz Motor6D procedural animation engine (Player + GK)
    ├── server/
    │   ├── init.server.luau         # Authoritative bootstrap, remotes & main loop
    │   ├── PitchBuilder.luau        # Clears legacy objects & builds pitch, markings, goals, stadium & 3D scoreboard
    │   ├── CharacterBuilder.luau    # Builds lean ~6.1-stud athletic footballer & goalkeeper rigs
    │   ├── BallController.luau      # Server-authoritative ball physics, Magnus spin, dribbling & kicks
    │   ├── GoalkeeperController.luau# Test goalkeeper dives, saves & long-ball clearance
    │   └── GoalManager.luau         # Strict full-cross goal detection, score lock, VFX & kickoff reset
    └── client/
        ├── init.client.luau         # Client bootstrap & 60Hz animation driver
        ├── PlayerController.luau    # Smooth accel/decel, stamina sprint, aiming, skills, tackles & recovery
        ├── CameraController.luau    # Dynamic attack follow & broadcast camera
        └── HUDController.luau       # Scoreboard, timer, feedback banners, meters, ball finder & control guide
```

## Controls

| Action | Default Binding | Notes |
| :--- | :--- | :--- |
| Move & Dribble | `W A S D` | Smooth acceleration/deceleration & natural dribble touches |
| Sprint | `Shift` | Uses stamina with brief exhaustion cooldown |
| Normal Shot / Volley / Bicycle Kick | `Left Mouse Button` (Hold) | Auto-triggers **Volley** or **Bicycle Kick** when ball is airborne in range |
| Curve Shot | `Right Mouse Button` or `E` (Hold) | Hold `A` or `D` to bend left/right |
| Rainbow Flick | `R` | Lifts a nearby grounded ball up & over to set up aerials |
| Standing Tackle / Poke | `F` | Quick forward foot poke with brief recovery |
| Slide Tackle | `C` | Low turf slide → fall/roll → stand-up recovery |
| Test Launch & Recovery | `X` | Triggers safe arcade knockback → land roll → stand-up |
| Goalkeeper Dive Left | `1` or `Left Arrow` | Keeper dives left across goal |
| Goalkeeper Dive Right | `2` or `Right Arrow` | Keeper dives right across goal |
| Goalkeeper Long Ball / Clear | `3` or `Up Arrow` | Keeper punts ball deep upfield |
| Reset Ball & Kickoff | `T` | Resets ball, player, and goalkeeper cleanly |
| Switch Camera View | `V` | Toggles Follow Attack Cam / High Broadcast Cam |
| Toggle Control Guide | `H` | Shows/hides the on-screen control guide |

## Running in Roblox Studio

```bash
git pull
rojo serve
```

Then connect with the **Rojo** plugin in Roblox Studio and press **Play**.
