# HIGH ROLLERS

A luxury social platform on Roblox: discover and join live rooms, sit at the table with
real avatars, and talk with Roblox chat and voice.

- **Lounge** place (start place, id 99768552237245): the menu screen where players create and join rooms.
- **Room** place (id 133179100953198): every room runs as its own reserved server.
- Universe id 10791992349.

## Setup (once)

1. Install [Rokit](https://github.com/rojo-rbx/rokit), then in this folder:
   ```
   rokit install          # Rojo, Selene, StyLua, Lune, luau-lsp at pinned versions
   rojo plugin install    # matching Rojo plugin for Studio (restart Studio after)
   ```
2. Open the folder in VS Code and accept the recommended extensions.

## Daily workflow

```
git pull
rojo serve lounge.project.json                 # Lounge place, default port 34872
rojo serve room.project.json --port 34873      # Room place, in a second terminal
```

In Studio, open the place and use **Plugins > Rojo > Connect** (set the port for Room).
Scripts are edited here, never in Studio. 3D environments are built in Studio and saved
to `assets/` with right-click > **Save to File**.

## Checks

```
stylua --check src                  # formatting
selene src                          # lint
rojo sourcemap lounge.project.json -o sourcemap.json
luau-lsp analyze --platform roblox --sourcemap sourcemap.json src   # types
lune run tests/unit/run             # unit tests
```

## Layout

| Path | Lands in | Holds |
| --- | --- | --- |
| `src/shared` | ReplicatedStorage.Shared | Theme tokens, Net (all remotes), Config, Util |
| `src/client` | StarterPlayerScripts.Client | UI core, components, screens, controllers |
| `src/server/common` | ServerScriptService.Common | Services used by both places |
| `src/server/lounge` | ServerScriptService.Lounge | Lounge-only services |
| `src/server/room` | ServerScriptService.Room | Room-only services |
| `assets/` | (uploaded / inserted in Studio) | Maps, icon atlas |
| `tests/unit` | (Lune, outside Studio) | Logic tests |

## Rules

- Clients send intents; servers validate, decide and broadcast.
- Every remote is declared once in `src/shared/Net/Definitions.luau` with validators and a rate limit.
- UI shows only controls that work. Colours, fonts and motion come only from `Theme`.
- No playable gambling, wagering or payouts. Roblox chat, voice and filtering only.

Icons: [Lucide](https://lucide.dev) (ISC licence, see `assets/icons/LICENSE-lucide.txt`).
