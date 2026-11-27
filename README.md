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
    │   └── init.server.luau
    ├── client/
    │   └── init.client.luau
    └── shared/
        └── Config.luau
```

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
