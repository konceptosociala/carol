# Carol scripting

Scripts are Lua 5.4 files in this folder. Every script runs as its own
coroutine, so it can be written top to bottom: `say(...)` returns when the
player closes the message, `move(...)` when the character arrives, and so on.

## When scripts run

| File | Runs when |
|---|---|
| `on_load/<map>.lua` | The map is entered (new game, `goto_level`). **Not** when a save is loaded. |
| `<name>.lua` | A trigger / interactive object / NPC named `<name>` fires (or the name in its `script` property). |
| `lib/*.lua` | Once at startup, in alphabetical order. Define shared helper functions here. |

While a script runs, the player can't move, talk or open the inventory (it's a cutscene;
the pause menu still works, but saving is disabled).
Call `background()` at the start of a script that should not block the player.

Saving is only possible when no script is running, so a script never has to
survive a save/load. Store story progress in flags and variables (they are saved).

Scripts have no access to files or the OS (`io`, `os`, `require`, `dofile`
are not available). `print(...)` writes to the game log.

## Map objects (Tiled)

Put objects on any object layer (by convention `Objects`). The object type is
Tiled's *Class* field or a custom string property `type`.

| Type | Shape | Properties |
|---|---|---|
| `spawn` | point/rect | `facing`. The player appears at `default` (or the first spawn) unless `goto_level` names another one. |
| `npc` | point/rect | `display_name`, `sprite` (default `anim/carol.png`, LPC 64x64 layout), `facing`, `script` (default: `<name>.lua` if it exists). Talk with the action key. |
| `trigger` | rect | `script`, `once` (bool: fire only once per save). Fires when the player's feet enter it. |
| `interactive` | rect | `script`. Runs when the player presses the action key facing it. |

The tile layers `Background` and `Collision` are drawn below characters,
`Upper` above them. Non-empty tiles of `Collision` are solid.

Coordinates in the API below are **tile** coordinates (column, row), starting at 0.
Character ids are `"player"` or the NPC's name on the map.

## API

### Dialog

| Function | |
|---|---|
| `say(text, ...)` | Shows a message; each argument is a page. Waits until closed. |
| `say_as(who, text, ...)` | Same, with a name tab. `who` is a character id (its display name is shown) or any text. |
| `choice({ "A", "B", ... })` | Shows options under the last message. Returns the chosen index (1-based). |
| `choice(prompt, { ... })` | Shows `prompt` with the options. |
| `choice_as(who, prompt, { ... })` | Same, with a name tab. |
| `notify(text)` | Short notification at the top of the screen. Doesn't wait. |

```lua
say_as("julia", "Will you help me find the key?")
local c = choice({ "Sure!", "Maybe later" })
if c == 1 then set_flag("quest_key") end
```

### Flow

| Function | |
|---|---|
| `wait(seconds)` | Pauses the script. |
| `parallel(fn, fn, ...)` | Runs the functions at the same time; returns when all are done. |
| `background()` | This script stops blocking the player's input. |

```lua
-- Julia and Carol walk at the same time
parallel(
    function() move("julia", 14, 13) end,
    function() move("player", 12, 13) end
)
```

### Characters

| Function | |
|---|---|
| `move(who, x, y)` | Walks to the tile (A* pathfinding) and waits. Returns `false` if there is no path. |
| `move_async(who, x, y)` | Starts walking and returns immediately. |
| `wait_move(who)` | Waits until the character stops walking. |
| `teleport(who, x, y [, dir])` | Moves instantly. `dir`: `"up"`, `"down"`, `"left"`, `"right"`. |
| `face(who, dir_or_id)` | Turns to a direction or towards another character. |
| `fall(who)` / `getup(who)` | Plays the animation and waits. |
| `tile_of(who)` | Returns `x, y`. |
| `npc_spawn(id, x, y [, sprite [, dir]])` | Creates an NPC on the current map. |
| `npc_remove(id)` / `npc_exists(id)` | |

Scripted walking ignores other characters (so they can pass through each other).

### Player

| Function | |
|---|---|
| `player_block()` / `player_unblock()` | Locks movement even outside scripts (stays locked until unblocked; saved). |
| `hurt(hp)` / `heal(hp)` / `health()` | Health is 0..100. At 0 the player falls and the game is over. |

### Items

Items are files in `assets/items/<id>`: the first line is the name, the rest is the description.

| Function | |
|---|---|
| `give_item(id [, count])` | Adds items and shows "Got: ...". |
| `take_item(id [, count])` | Removes items; returns `false` (and removes nothing) if there are not enough. |
| `has_item(id [, count])` / `item_count(id)` | |

### World and effects

| Function | |
|---|---|
| `goto_level(map [, spawn [, fade]])` | Loads `assets/tmx/<map>.tmx`. With `fade` (`"black"`/`"white"`) it fades out and back in, waiting for it. The calling script keeps running on the new map. |
| `map_name()` | Current map. |
| `fade_out([color [, seconds]])` / `fade_in([seconds])` | Waits for the fade. Colors: `"black"`, `"white"`, `"red"`. |
| `flash([color])` | Quick flash. Doesn't wait. |
| `set_bg(color)` / `set_bg(nil)` | Solid screen over the map (for letters, intros). Dialogs are drawn on top. |

### Story state (saved)

| Function | |
|---|---|
| `flag(name)` / `set_flag(name)` / `clear_flag(name)` | Boolean flags. |
| `get_var(name)` / `set_var(name, number)` | Numbers (default 0). |
