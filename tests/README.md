# Tests

Test scripts are Lua files that drive the game headless (SDL dummy video
driver). They can use the whole [scripting API](../assets/scripts/README.md)
plus a few debug-only functions:

| Function | |
|---|---|
| `press(action)` | Simulates a key: `confirm`, `cancel`, `up`, `down`, `left`, `right`, `inventory`. |
| `screenshot(path)` | Saves a PNG of the next frame. `TEST_OUT` is the output folder. |
| `save_game()` | Writes the save slot (even while scripts run). |
| `dialog_open()` / `input_locked()` | |
| `quit()` | Exits the game. |

Test scripts don't block the player's input and keep running behind menus.
A test passes when it prints `TEST PASSED` (see `smoke.lua`).

```sh
tests/run.sh smoke load                    # uses ./build (debug build)
BUILD=build-test tests/run.sh smoke load   # another build directory
```

`load` checks the save written by `smoke`, so run them in this order.
Screenshots, logs and the test save go to `<build>/test-out/` (your real
save is not touched).

Environment variables (debug builds only): `CAROL_TEST=<file.lua>` starts a
new game and runs the test, `CAROL_TEST_LOAD=1` starts from the save
instead, `CAROL_MENU_SHOT=<file.png>` screenshots the main menu and exits.
