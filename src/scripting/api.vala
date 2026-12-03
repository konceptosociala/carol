using Carol.Utils;
using Carol.Utils.Math;
using Carol.Characters;
using Carol.Gameplay;
using Carol.Maps;

namespace Carol.Scripting {

    // -------------------------------------------------------------------- //
    //  Waits used by the API
    // -------------------------------------------------------------------- //

    public class TimeWait : Wait {
        private float remaining;

        public TimeWait(float seconds) {
            remaining = seconds;
        }

        public override void tick(float dt) {
            remaining -= dt;
        }

        public override bool is_done(World world) {
            return remaining <= 0;
        }
    }

    public class DialogWait : Wait {
        private bool is_choice;

        public DialogWait(bool is_choice) {
            this.is_choice = is_choice;
        }

        public override bool is_done(World world) {
            return !world.dialog.is_open;
        }

        public override int push_results(Lua.State L, World world) {
            if (!is_choice) {
                return 0;
            }
            L.push_integer(world.dialog.choice_result);
            return 1;
        }
    }

    /** Waits until a character stops walking along its path. */
    public class MoveWait : Wait {
        private string id;

        public MoveWait(string id) {
            this.id = id;
        }

        public override bool is_done(World world) {
            Character? c = world.find_character(id);
            return c == null || !((!) c).is_following;
        }

        public override int push_results(Lua.State L, World world) {
            L.push_boolean(true);
            return 1;
        }
    }

    /** Waits until a fall / get-up animation is over. */
    public class LayWait : Wait {
        private string id;

        public LayWait(string id) {
            this.id = id;
        }

        public override bool is_done(World world) {
            Character? c = world.find_character(id);
            return c == null || !((!) c).is_lay_animating;
        }
    }

    public class EffectWait : Wait {
        public override bool is_done(World world) {
            return !world.effects.is_busy;
        }
    }

    /** Fade out -> load the map -> fade in. */
    public class LevelWait : Wait {
        private string map_name;
        private string? spawn;
        private bool loaded = false;

        public LevelWait(string map_name, string? spawn) {
            this.map_name = map_name;
            this.spawn = spawn;
        }

        public override bool is_done(World world) {
            if (world.effects.is_busy) {
                return false;
            }
            if (!loaded) {
                loaded = true;
                try {
                    world.load_map(map_name, spawn);
                } catch (Error e) {
                    Debug.error(e.message);
                }
                world.effects.fade_in(0.4f);
                return false;
            }
            return true;
        }
    }

    // -------------------------------------------------------------------- //
    //  API functions
    // -------------------------------------------------------------------- //

    /**
     * Functions available to Lua scripts. See assets/scripts/README.md.
     *
     * Note on yields: `lua_yield` and `luaL_check*` errors leave the C
     * function with a longjmp, so yielding functions only keep unowned
     * locals (anything owned would leak).
     */
    namespace Api {

        public void register(Lua.State L) {
            // Dialog
            L.push_cfunction(say); L.set_global("say");
            L.push_cfunction(say_as); L.set_global("say_as");
            L.push_cfunction(choice); L.set_global("choice");
            L.push_cfunction(choice_as); L.set_global("choice_as");
            L.push_cfunction(notify); L.set_global("notify");

            // Flow
            L.push_cfunction(wait); L.set_global("wait");
            L.push_cfunction(parallel); L.set_global("parallel");
            L.push_cfunction(background); L.set_global("background");
            L.push_cfunction(print); L.set_global("print");

            // Characters
            L.push_cfunction(move); L.set_global("move");
            L.push_cfunction(move_async); L.set_global("move_async");
            L.push_cfunction(wait_move); L.set_global("wait_move");
            L.push_cfunction(teleport); L.set_global("teleport");
            L.push_cfunction(face); L.set_global("face");
            L.push_cfunction(fall); L.set_global("fall");
            L.push_cfunction(getup); L.set_global("getup");
            L.push_cfunction(tile_of); L.set_global("tile_of");
            L.push_cfunction(npc_spawn); L.set_global("npc_spawn");
            L.push_cfunction(npc_remove); L.set_global("npc_remove");
            L.push_cfunction(npc_exists); L.set_global("npc_exists");

            // Player
            L.push_cfunction(player_block); L.set_global("player_block");
            L.push_cfunction(player_unblock); L.set_global("player_unblock");
            L.push_cfunction(hurt); L.set_global("hurt");
            L.push_cfunction(heal); L.set_global("heal");
            L.push_cfunction(health); L.set_global("health");

            // Items
            L.push_cfunction(give_item); L.set_global("give_item");
            L.push_cfunction(take_item); L.set_global("take_item");
            L.push_cfunction(has_item); L.set_global("has_item");
            L.push_cfunction(item_count); L.set_global("item_count");

            // World & effects
            L.push_cfunction(goto_level); L.set_global("goto_level");
            L.push_cfunction(map_name); L.set_global("map_name");
            L.push_cfunction(fade_out); L.set_global("fade_out");
            L.push_cfunction(fade_in); L.set_global("fade_in");
            L.push_cfunction(flash); L.set_global("flash");
            L.push_cfunction(set_bg); L.set_global("set_bg");

            // State
            L.push_cfunction(flag); L.set_global("flag");
            L.push_cfunction(set_flag); L.set_global("set_flag");
            L.push_cfunction(clear_flag); L.set_global("clear_flag");
            L.push_cfunction(get_var); L.set_global("get_var");
            L.push_cfunction(set_var); L.set_global("set_var");
        }

        // ---------------------------------------------------------------- //
        //  Helpers
        // ---------------------------------------------------------------- //

        private unowned World world() {
            return ((!) ScriptRunner.active).world;
        }

        private int fail(Lua.State L, string message) {
            L.push_string(message);
            return L.error();
        }

        /** Suspends the calling script until `w` is done. */
        private int suspend(Lua.State L, owned Wait w) {
            if (!attach_wait(L, (owned) w)) {
                return fail(L, "this function can only be called from a running script");
            }
            // No owned locals here: yielding leaves this function with a longjmp
            return L.yield(0);
        }

        private bool attach_wait(Lua.State L, owned Wait w) {
            Task? task = ((!) ScriptRunner.active).find(L);
            if (task == null) {
                return false;
            }
            ((!) task).wait = (owned) w;
            return true;
        }

        private string[] strings_from(Lua.State L, int first) {
            string[] result = {};
            for (int i = first; i <= L.get_top(); i++) {
                result += L.check_string(i);
            }
            return result;
        }

        private string[] string_table(Lua.State L, int index) {
            L.check_type(index, Lua.Type.TABLE);
            string[] result = {};
            int64 n = (int64) L.raw_len(index);
            for (int64 i = 1; i <= n; i++) {
                L.raw_geti(index, i);
                result += L.to_string(-1) ?? "";
                L.pop(1);
            }
            return result;
        }

        private Character? character_arg(Lua.State L, int index) {
            unowned string id = L.check_string(index);
            return world().find_character(id);
        }

        private Direction? direction_arg(Lua.State L, int index) {
            if (L.type(index) == Lua.Type.NONE || L.type(index) == Lua.Type.NIL) {
                return null;
            }
            unowned string s = L.check_string(index);
            Direction? d = Direction.from_string(s);
            if (d == null) {
                L.arg_error(index, "direction must be up, down, left or right");
            }
            return d;
        }

        private Color color_arg(Lua.State L, int index, string def) {
            unowned string? name = L.opt_string(index, def);
            Color? c = Color.from_name(name ?? def);
            if (c == null) {
                L.arg_error(index, "color must be black, white or red");
            }
            return (!) c;
        }

        // ---------------------------------------------------------------- //
        //  Dialog
        // ---------------------------------------------------------------- //

        /** say(text, ...) — one page per argument. */
        private int say(Lua.State L) {
            world().dialog.show(null, strings_from(L, 1));
            return suspend(L, new DialogWait(false));
        }

        /** say_as(who, text, ...) — `who` is a character id or any name. */
        private int say_as(Lua.State L) {
            unowned string who = L.check_string(1);
            world().dialog.show(world().display_name(who), strings_from(L, 2));
            return suspend(L, new DialogWait(false));
        }

        /** choice(options) or choice(prompt, options) -> index (1-based). */
        private int choice(Lua.State L) {
            if (L.type(1) == Lua.Type.TABLE) {
                world().dialog.show_choice(null, null, string_table(L, 1));
            } else {
                unowned string prompt = L.check_string(1);
                world().dialog.show_choice(null, prompt, string_table(L, 2));
            }
            return suspend(L, new DialogWait(true));
        }

        /** choice_as(who, prompt, options) -> index (1-based). */
        private int choice_as(Lua.State L) {
            unowned string who = L.check_string(1);
            unowned string prompt = L.check_string(2);
            world().dialog.show_choice(world().display_name(who), prompt, string_table(L, 3));
            return suspend(L, new DialogWait(true));
        }

        /** notify(text) — short message at the top of the screen. */
        private int notify(Lua.State L) {
            world().toast.show(L.check_string(1));
            return 0;
        }

        // ---------------------------------------------------------------- //
        //  Flow
        // ---------------------------------------------------------------- //

        /** wait(seconds) */
        private int wait(Lua.State L) {
            float seconds = (float) L.check_number(1);
            return suspend(L, new TimeWait(seconds));
        }

        /** parallel(fn, fn, ...) — runs all functions at once, returns when all finish. */
        private int parallel(Lua.State L) {
            int n = L.get_top();
            for (int i = 1; i <= n; i++) {
                L.check_type(i, Lua.Type.FUNCTION);
            }
            if (!start_parallel(L, n)) {
                return fail(L, "parallel() can only be called from a running script");
            }
            return L.yield(0);
        }

        private bool start_parallel(Lua.State L, int n) {
            var runner = (!) ScriptRunner.active;
            Task? parent = runner.find(L);
            if (parent == null) {
                return false;
            }

            Task[] children = {};
            for (int i = 1; i <= n; i++) {
                children += runner.spawn_function(L, i, "%s/parallel#%d".printf(((!) parent).name, i), ((!) parent).blocking);
            }
            ((!) parent).wait = new TasksWait(children);
            return true;
        }

        /** background() — this script no longer blocks the player's input. */
        private int background(Lua.State L) {
            Task? task = ((!) ScriptRunner.active).find(L);
            if (task != null) {
                ((!) task).blocking = false;
            }
            return 0;
        }

        private int print(Lua.State L) {
            var sb = new StringBuilder();
            for (int i = 1; i <= L.get_top(); i++) {
                if (i > 1) sb.append("\t");
                switch (L.type(i)) {
                    case Lua.Type.NIL: sb.append("nil"); break;
                    case Lua.Type.BOOLEAN: sb.append(L.to_boolean(i) ? "true" : "false"); break;
                    case Lua.Type.NUMBER:
                    case Lua.Type.STRING: sb.append(L.to_string(i) ?? ""); break;
                    default: sb.append("<object>"); break;
                }
            }
            Debug.info("[lua] " + sb.str);
            return 0;
        }

        // ---------------------------------------------------------------- //
        //  Characters ("player" or an NPC id)
        // ---------------------------------------------------------------- //

        /** Starts walking; returns false if the character or path does not exist. */
        private bool start_move(Lua.State L) {
            Character? c = character_arg(L, 1);
            int x = (int) L.check_integer(2);
            int y = (int) L.check_integer(3);

            if (c == null) {
                Debug.warn("move: no character `%s`".printf(L.to_string(1) ?? ""));
                return false;
            }

            MapPath? path = world().path_to((!) c, MapCoord(x, y));
            if (path == null) {
                Debug.warn("move: no path for `%s` to (%d, %d)".printf(((!) c).id, x, y));
                return false;
            }

            ((!) c).follow((!) path);
            return true;
        }

        /** move(who, x, y) -> bool — walks to tile (x, y) and waits. */
        private int move(Lua.State L) {
            if (!start_move(L)) {
                L.push_boolean(false);
                return 1;
            }
            return suspend(L, new MoveWait(L.check_string(1)));
        }

        /** move_async(who, x, y) -> bool — starts walking, does not wait. */
        private int move_async(Lua.State L) {
            L.push_boolean(start_move(L));
            return 1;
        }

        /** wait_move(who) — waits until the character stops walking. */
        private int wait_move(Lua.State L) {
            return suspend(L, new MoveWait(L.check_string(1)));
        }

        /** teleport(who, x, y [, dir]) */
        private int teleport(Lua.State L) {
            Character? c = character_arg(L, 1);
            int x = (int) L.check_integer(2);
            int y = (int) L.check_integer(3);
            Direction? dir = direction_arg(L, 4);

            if (c == null || world().map == null) {
                return fail(L, "teleport: no character `%s`".printf(L.to_string(1) ?? ""));
            }

            ((!) c).stop();
            ((!) c).set_feet(((!) world().map).tile_center(MapCoord(x, y)));
            if (dir != null) {
                ((!) c).facing = (!) dir;
            }
            return 0;
        }

        /** face(who, dir_or_character) */
        private int face(Lua.State L) {
            Character? c = character_arg(L, 1);
            unowned string target = L.check_string(2);
            if (c == null) {
                return fail(L, "face: no character `%s`".printf(L.to_string(1) ?? ""));
            }

            Direction? dir = Direction.from_string(target);
            if (dir != null) {
                ((!) c).facing = (!) dir;
                return 0;
            }

            Character? other = world().find_character(target);
            if (other == null) {
                return fail(L, "face: `%s` is neither a direction nor a character".printf(target));
            }
            ((!) c).face_towards(((!) other).feet);
            return 0;
        }

        /** Starts falling / getting up; false if there is no such character. */
        private bool start_lay(Lua.State L, bool down) {
            Character? c = character_arg(L, 1);
            if (c == null) {
                return false;
            }
            if (down) {
                ((!) c).fall();
            } else {
                ((!) c).get_up();
            }
            return true;
        }

        /** fall(who) — plays the fall animation and waits. */
        private int fall(Lua.State L) {
            if (!start_lay(L, true)) {
                return fail(L, "fall: no such character");
            }
            return suspend(L, new LayWait(L.check_string(1)));
        }

        /** getup(who) — plays the get-up animation and waits. */
        private int getup(Lua.State L) {
            if (!start_lay(L, false)) {
                return fail(L, "getup: no such character");
            }
            return suspend(L, new LayWait(L.check_string(1)));
        }

        /** tile_of(who) -> x, y */
        private int tile_of(Lua.State L) {
            Character? c = character_arg(L, 1);
            if (c == null || world().map == null) {
                return fail(L, "tile_of: no character `%s`".printf(L.to_string(1) ?? ""));
            }
            MapCoord t = ((!) c).tile((!) world().map);
            L.push_integer(t.x);
            L.push_integer(t.y);
            return 2;
        }

        /** npc_spawn(id, x, y [, sprite [, dir]]) */
        private int npc_spawn(Lua.State L) {
            unowned string id = L.check_string(1);
            int x = (int) L.check_integer(2);
            int y = (int) L.check_integer(3);
            unowned string? sprite = L.opt_string(4, null);
            Direction? dir = direction_arg(L, 5);

            if (id == "player" || world().find_npc(id) != null) {
                return fail(L, "npc_spawn: character `%s` already exists".printf(id));
            }

            try {
                var npc = world().spawn_npc(id, sprite);
                npc.set_feet(((!) world().map).tile_center(MapCoord(x, y)));
                if (dir != null) {
                    npc.facing = (!) dir;
                }
            } catch (Error e) {
                return fail(L, "npc_spawn: " + e.message);
            }
            return 0;
        }

        /** npc_remove(id) -> bool */
        private int npc_remove(Lua.State L) {
            L.push_boolean(world().remove_npc(L.check_string(1)));
            return 1;
        }

        /** npc_exists(id) -> bool */
        private int npc_exists(Lua.State L) {
            L.push_boolean(world().find_npc(L.check_string(1)) != null);
            return 1;
        }

        // ---------------------------------------------------------------- //
        //  Player
        // ---------------------------------------------------------------- //

        private int player_block(Lua.State L) {
            world().player.blocked = true;
            return 0;
        }

        private int player_unblock(Lua.State L) {
            world().player.blocked = false;
            return 0;
        }

        /** hurt(hp) */
        private int hurt(Lua.State L) {
            world().player.health -= (int) L.check_integer(1);
            return 0;
        }

        /** heal(hp) */
        private int heal(Lua.State L) {
            world().player.health += (int) L.check_integer(1);
            return 0;
        }

        /** health() -> hp */
        private int health(Lua.State L) {
            L.push_integer(world().player.health);
            return 1;
        }

        // ---------------------------------------------------------------- //
        //  Items
        // ---------------------------------------------------------------- //

        /** give_item(id [, count]) */
        private int give_item(Lua.State L) {
            unowned string id = L.check_string(1);
            int count = (int) L.opt_integer(2, 1);

            if (!world().state.inventory.add(id, count)) {
                return fail(L, "give_item: unknown item `%s`".printf(id));
            }

            var item = (!) ItemRegistry.get(id);
            world().toast.show(count > 1 ? "Got: %s x%d".printf(item.name, count) : "Got: " + item.name);
            return 0;
        }

        /** take_item(id [, count]) -> bool */
        private int take_item(Lua.State L) {
            unowned string id = L.check_string(1);
            int count = (int) L.opt_integer(2, 1);
            L.push_boolean(world().state.inventory.remove(id, count));
            return 1;
        }

        /** has_item(id [, count]) -> bool */
        private int has_item(Lua.State L) {
            unowned string id = L.check_string(1);
            int count = (int) L.opt_integer(2, 1);
            L.push_boolean(world().state.inventory.count(id) >= count);
            return 1;
        }

        /** item_count(id) -> n */
        private int item_count(Lua.State L) {
            L.push_integer(world().state.inventory.count(L.check_string(1)));
            return 1;
        }

        // ---------------------------------------------------------------- //
        //  World & effects
        // ---------------------------------------------------------------- //

        /** goto_level(map [, spawn [, fade_color]]) */
        private int goto_level(Lua.State L) {
            unowned string map = L.check_string(1);
            unowned string? spawn = L.opt_string(2, null);
            bool fade = L.type(3) != Lua.Type.NONE && L.type(3) != Lua.Type.NIL;

            if (!World.map_exists(map)) {
                return fail(L, "goto_level: no map `%s`".printf(map));
            }

            if (!fade) {
                try {
                    world().load_map(map, spawn);
                } catch (Error e) {
                    return fail(L, "goto_level: " + e.message);
                }
                return 0;
            }

            world().effects.fade_out(color_arg(L, 3, "black"), 0.4f);
            return suspend(L, new LevelWait(map, spawn));
        }

        /** map_name() -> name */
        private int map_name(Lua.State L) {
            L.push_string(world().map != null ? ((!) world().map).name : "");
            return 1;
        }

        /** fade_out([color [, seconds]]) — waits until the screen is covered. */
        private int fade_out(Lua.State L) {
            Color c = color_arg(L, 1, "black");
            float seconds = (float) L.opt_number(2, 0.5);
            world().effects.fade_out(c, seconds);
            return suspend(L, new EffectWait());
        }

        /** fade_in([seconds]) — waits until the screen is visible again. */
        private int fade_in(Lua.State L) {
            float seconds = (float) L.opt_number(1, 0.5);
            world().effects.fade_in(seconds);
            return suspend(L, new EffectWait());
        }

        /** flash([color]) — does not wait. */
        private int flash(Lua.State L) {
            world().effects.flash(color_arg(L, 1, "white"));
            return 0;
        }

        /** set_bg(color) / set_bg(nil) — solid screen over the map (for letters, intros). */
        private int set_bg(Lua.State L) {
            if (L.type(1) == Lua.Type.NONE || L.type(1) == Lua.Type.NIL) {
                world().effects.background = null;
            } else {
                world().effects.background = color_arg(L, 1, "black");
            }
            return 0;
        }

        // ---------------------------------------------------------------- //
        //  State (saved)
        // ---------------------------------------------------------------- //

        private int flag(Lua.State L) {
            L.push_boolean(world().state.flags.contains(L.check_string(1)));
            return 1;
        }

        private int set_flag(Lua.State L) {
            world().state.flags.add(L.check_string(1));
            return 0;
        }

        private int clear_flag(Lua.State L) {
            world().state.flags.remove(L.check_string(1));
            return 0;
        }

        private int get_var(Lua.State L) {
            L.push_number(world().state.get_var(L.check_string(1)));
            return 1;
        }

        private int set_var(Lua.State L) {
            unowned string name = L.check_string(1);
            world().state.set_var(name, L.check_number(2));
            return 0;
        }
    }
}
