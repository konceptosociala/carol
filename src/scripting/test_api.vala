#if DEBUG
using Carol.Utils;
using Carol.Gameplay;

namespace Carol.Scripting {

    /**
     * Extra functions for automated test scripts (debug builds only).
     * Run with: CAROL_TEST=tests/smoke.lua ./build/carol
     * See tests/README.md.
     */
    namespace TestApi {

        public void register(Lua.State L) {
            L.push_cfunction(press); L.set_global("press");
            L.push_cfunction(screenshot); L.set_global("screenshot");
            L.push_cfunction(save_game); L.set_global("save_game");
            L.push_cfunction(quit); L.set_global("quit");
            L.push_cfunction(dialog_open); L.set_global("dialog_open");
            L.push_cfunction(input_locked); L.set_global("input_locked");

            // Where tests put screenshots (CAROL_TEST_OUT, set by tests/run.sh)
            L.push_string(Environment.get_variable("CAROL_TEST_OUT") ?? "build/test-out/");
            L.set_global("TEST_OUT");
        }

        private unowned World world() {
            return ((!) ScriptRunner.active).world;
        }

        /** press(action) — simulates a key press: confirm, cancel, up, down, left, right, inventory. */
        private int press(Lua.State L) {
            SDL.Keyboard.Scancode code;
            switch (L.check_string(1)) {
                case "confirm": code = SDL.Keyboard.Scancode.RETURN; break;
                case "cancel": code = SDL.Keyboard.Scancode.ESCAPE; break;
                case "up": code = SDL.Keyboard.Scancode.UP; break;
                case "down": code = SDL.Keyboard.Scancode.DOWN; break;
                case "left": code = SDL.Keyboard.Scancode.LEFT; break;
                case "right": code = SDL.Keyboard.Scancode.RIGHT; break;
                case "inventory": code = SDL.Keyboard.Scancode.TAB; break;
                default: return L.arg_error(1, "unknown action");
            }

            SDL.Events.Event e = {};
            e.type = SDL.Events.EventType.KEY_DOWN;
            e.key.scancode = code;
            e.key.down = true;
            SDL.Events.push_event(ref e);

            e.type = SDL.Events.EventType.KEY_UP;
            e.key.down = false;
            SDL.Events.push_event(ref e);
            return 0;
        }

        /** screenshot(path) — saves a PNG of the next frame. */
        private int screenshot(Lua.State L) {
            world().screenshot_path = L.check_string(1);
            return 0;
        }

        /** save_game() — writes the save slot, even while scripts run. */
        private int save_game(Lua.State L) {
            try {
                SaveGame.save(world());
            } catch (Error e) {
                L.push_string("save_game: " + e.message);
                return L.error();
            }
            return 0;
        }

        private int quit(Lua.State L) {
            world().quit_requested = true;
            return 0;
        }

        private int dialog_open(Lua.State L) {
            L.push_boolean(world().dialog.is_open);
            return 1;
        }

        private int input_locked(Lua.State L) {
            L.push_boolean(world().input_locked);
            return 1;
        }
    }
}
#endif
