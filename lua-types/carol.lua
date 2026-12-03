---@meta
-- Type definitions of the Carol scripting API for lua-language-server.
-- Not loaded by the game: keep in sync with src/scripting/api.vala.

---A character id: `"player"` or an NPC's name on the map.
---@alias CharacterId "player"|string

---@alias Direction "up"|"down"|"left"|"right"

---@alias ScreenColor "black"|"white"|"red"

-- Dialog -------------------------------------------------------------------

---Shows a message; each argument is a page. Waits until the player closes it.
---@param text string
---@param ... string more pages
function say(text, ...) end

---Shows a message with a name tab. `who` is a character id (its display name is shown) or any text.
---@param who CharacterId
---@param text string
---@param ... string more pages
function say_as(who, text, ...) end

---Shows options and waits for the player's pick.
---
---`choice({ "A", "B" })` shows them under the last message;
---`choice(prompt, { "A", "B" })` shows them under `prompt`.
---@param prompt_or_options string|string[]
---@param options? string[]
---@return integer index 1-based index of the chosen option
function choice(prompt_or_options, options) end

---Shows `prompt` with a name tab and options; waits for the pick.
---@param who CharacterId
---@param prompt string
---@param options string[]
---@return integer index 1-based index of the chosen option
function choice_as(who, prompt, options) end

---Short notification at the top of the screen. Doesn't wait.
---@param text string
function notify(text) end

-- Flow ---------------------------------------------------------------------

---Pauses the script.
---@param seconds number
function wait(seconds) end

---Runs the functions at the same time; returns when all of them are done.
---@param ... fun()
function parallel(...) end

---This script stops blocking the player's input (it is no longer a cutscene).
function background() end

-- Characters ---------------------------------------------------------------

---Walks to the tile using pathfinding and waits until arrival.
---@param who CharacterId
---@param x integer tile column
---@param y integer tile row
---@return boolean ok false if the character or a path doesn't exist
function move(who, x, y) end

---Starts walking to the tile and returns immediately.
---@param who CharacterId
---@param x integer tile column
---@param y integer tile row
---@return boolean ok false if the character or a path doesn't exist
function move_async(who, x, y) end

---Waits until the character stops walking.
---@param who CharacterId
function wait_move(who) end

---Moves the character to the tile instantly.
---@param who CharacterId
---@param x integer tile column
---@param y integer tile row
---@param dir? Direction
function teleport(who, x, y, dir) end

---Turns to a direction, or towards another character.
---@param who CharacterId
---@param target Direction|CharacterId
function face(who, target) end

---Plays the fall animation and waits.
---@param who CharacterId
function fall(who) end

---Plays the get-up animation and waits.
---@param who CharacterId
function getup(who) end

---Returns the tile the character stands on.
---@param who CharacterId
---@return integer x
---@return integer y
function tile_of(who) end

---Creates an NPC on the current map.
---@param id string
---@param x integer tile column
---@param y integer tile row
---@param sprite? string sprite sheet relative to assets/; by default anim/<id>.png, or anim/<name>.png for ids like <name>_2
---@param dir? Direction
function npc_spawn(id, x, y, sprite, dir) end

---Removes an NPC from the current map.
---@param id string
---@return boolean removed
function npc_remove(id) end

---@param id string
---@return boolean
function npc_exists(id) end

-- Player -------------------------------------------------------------------

---Locks the player's movement until `player_unblock()` (saved).
function player_block() end

---Unlocks the player's movement.
function player_unblock() end

---Takes health. At 0 the player falls and the game is over.
---@param hp integer
function hurt(hp) end

---Restores health (max 100).
---@param hp integer
function heal(hp) end

---@return integer hp 0..100
function health() end

-- Items --------------------------------------------------------------------

---Adds items (from assets/items/<id>) and shows "Got: ...". Errors on unknown ids.
---@param id string
---@param count? integer default 1
function give_item(id, count) end

---Removes items.
---@param id string
---@param count? integer default 1
---@return boolean ok false (and nothing removed) if there are not enough
function take_item(id, count) end

---@param id string
---@param count? integer default 1
---@return boolean
function has_item(id, count) end

---@param id string
---@return integer
function item_count(id) end

-- World & effects ----------------------------------------------------------

---Loads assets/tmx/<map>.tmx and places the player at `spawn`.
---With `fade` it fades out and in, waiting for it. The script keeps running on the new map.
---@param map string
---@param spawn? string spawn point name (default "default")
---@param fade? ScreenColor
function goto_level(map, spawn, fade) end

---@return string name the current map
function map_name() end

---Fades the screen to a color and waits.
---@param color? ScreenColor default "black"
---@param seconds? number default 0.5
function fade_out(color, seconds) end

---Fades the screen back in and waits.
---@param seconds? number default 0.5
function fade_in(seconds) end

---Quick flash. Doesn't wait.
---@param color? ScreenColor default "white"
function flash(color) end

---Solid screen over the map (for letters, intros); `nil` removes it. Dialogs are drawn on top.
---@param color ScreenColor|nil
function set_bg(color) end

-- Story state (saved) -------------------------------------------------------

---@param name string
---@return boolean
function flag(name) end

---@param name string
function set_flag(name) end

---@param name string
function clear_flag(name) end

---@param name string
---@return number value 0 if never set
function get_var(name) end

---@param name string
---@param value number
function set_var(name, value) end

-- Test mode (debug builds, tests/*.lua only) --------------------------------

---Output folder for test screenshots.
---@type string
TEST_OUT = ""

---[tests only] Simulates a key press.
---@param action "confirm"|"cancel"|"up"|"down"|"left"|"right"|"inventory"
function press(action) end

---[tests only] Saves a PNG of the next frame.
---@param path string
function screenshot(path) end

---[tests only] Writes the save slot, even while scripts run.
function save_game() end

---[tests only] Exits the game.
function quit() end

---[tests only]
---@return boolean
function dialog_open() end

---[tests only]
---@return boolean
function input_locked() end

---[tests only] Display name, sprite path and walk speed of a character.
---@param who string
---@return string? name
---@return string? sprite
---@return number? speed
function character_info(who) end
