# Carol

A small top-down RPG engine in Vala + SDL3. Maps are made in [Tiled](https://www.mapeditor.org/),
cutscenes and dialogs are Lua scripts.

## Build & run

```sh
git submodule update --init   # libs/tmx, libs/lua
meson setup build --wipe      # add --buildtype=debug for debug tools
meson compile -C build
./build/carol
```

## Controls

| Key | |
|---|---|
| Arrows / WASD | Move, select |
| Enter / Space / Z / E | Talk, use, confirm |
| Tab / I | Inventory |
| Esc / X | Pause menu (save, load), close |

Debug builds also have: F1 for the debug overlay (collisions, objects,
hitboxes), left click to show the A* path to a tile, right click to walk there.

## Making content

- Maps: `assets/tmx/<name>.tmx`. The game starts on `yellow_town_01`.
- Scripts, map object conventions and the Lua API: [assets/scripts/README.md](assets/scripts/README.md).
- Items: `assets/items/<id>` (first line: name, rest: description).
- Automated tests: [tests/README.md](tests/README.md).

The game is saved to `$XDG_DATA_HOME/carol/save.ini` (one slot).
