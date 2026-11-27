# Roblox_Slop

Basic Rojo-compatible Roblox game template written in Luau.

## Structure

```text
Roblox_Slop/
├── default.project.json
├── .gitignore
├── README.md
└── src/
    ├── server/
    │   ├── init.server.luau
    │   └── WorldBuilder.luau
    ├── client/
    │   └── init.client.luau
    └── shared/
        └── Config.luau
```

- `default.project.json` — Rojo project mapping (`ReplicatedStorage`, `ServerScriptService`, `StarterPlayerScripts`)
- `src/server/init.server.luau` — Server entry point (builds the world and initializes player `leaderstats`)
- `src/server/WorldBuilder.luau` — Generates a grassy ground plane, a `SpawnLocation`, and procedurally placed trees with a clear spawn area
- `src/client/init.client.luau` — Client entry point
- `src/shared/Config.luau` — Shared game and world configuration

## Getting Started

1. Install [Rojo](https://rojo.space/) and the Rojo plugin in Roblox Studio.
2. Build a place file:
   ```bash
   rojo build -o "Roblox_Slop.rbxlx"
   ```
3. Or start a live sync server:
   ```bash
   rojo serve
   ```
