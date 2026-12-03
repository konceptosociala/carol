using Carol.Utils;
using Carol.Characters;
using Carol.Maps;

namespace Carol.Gameplay {

    public errordomain SaveError {
        INVALID
    }

    /**
     * The single save slot: `$XDG_DATA_HOME/carol/save.ini` (GLib.KeyFile).
     * Saving is only possible while no script is running, so no coroutine
     * state has to be stored.
     */
    namespace SaveGame {
        private const int VERSION = 1;

        public string path() {
            return Path.build_filename(Environment.get_user_data_dir(), "carol", "save.ini");
        }

        public bool exists() {
            return FileUtils.test(path(), FileTest.EXISTS);
        }

        /** Short description for menus, e.g. "yellow_town_01, 2026-12-03 21:40". */
        public string? describe() {
            try {
                var kf = new KeyFile();
                kf.load_from_file(path(), KeyFileFlags.NONE);
                return "%s, %s".printf(kf.get_string("player", "map"), kf.get_string("meta", "saved_at"));
            } catch (Error e) {
                return null;
            }
        }

        public void save(World world) throws Error {
            if (world.map == null) {
                throw new SaveError.INVALID("No map loaded");
            }

            var kf = new KeyFile();
            var player = world.player;

            kf.set_integer("meta", "version", VERSION);
            kf.set_string("meta", "saved_at", new DateTime.now_local().format("%Y-%m-%d %H:%M"));

            kf.set_string("player", "map", ((!) world.map).name);
            kf.set_double("player", "x", player.feet.x);
            kf.set_double("player", "y", player.feet.y);
            kf.set_string("player", "facing", player.facing.to_string());
            kf.set_integer("player", "health", player.health);
            kf.set_boolean("player", "fallen", player.lay_status != LayStatus.STANDING);
            kf.set_boolean("player", "blocked", player.blocked);

            string[] items = {};
            foreach (var s in world.state.inventory.stacks) {
                items += "%s:%d".printf(s.item.id, s.count);
            }
            kf.set_string_list("state", "items", items);
            kf.set_string_list("state", "flags", world.state.flags.to_array());
            kf.set_string_list("state", "used_triggers", world.state.used_triggers.to_array());

            foreach (var e in world.state.vars.entries) {
                kf.set_double("vars", e.key, (!) e.value);
            }

            // NPCs of the current map, including ones spawned or moved by scripts
            string[] npc_ids = {};
            foreach (var npc in world.npcs) {
                npc_ids += npc.id;
                string group = "npc:" + npc.id;
                kf.set_string(group, "sprite", npc.sprite_path);
                kf.set_string(group, "display_name", npc.display_name);
                kf.set_double(group, "x", npc.feet.x);
                kf.set_double(group, "y", npc.feet.y);
                kf.set_string(group, "facing", npc.facing.to_string());
                kf.set_string(group, "script", npc.script ?? "");
            }
            kf.set_string_list("map", "npcs", npc_ids);

            DirUtils.create_with_parents(Path.get_dirname(path()), 0755);
            kf.save_to_file(path());
            Debug.info("Game saved to " + path());
        }

        /** Restores the save into a freshly created world. */
        public void load(World world) throws Error {
            var kf = new KeyFile();
            kf.load_from_file(path(), KeyFileFlags.NONE);

            int version = kf.get_integer("meta", "version");
            if (version != VERSION) {
                throw new SaveError.INVALID("Unsupported save version %d".printf(version));
            }

            world.scripts.stop_all();
            world.dialog.close();
            world.effects.reset();

            // Story state
            var state = world.state;
            state.inventory.clear();
            foreach (string entry in kf.get_string_list("state", "items")) {
                string[] parts = entry.split(":", 2);
                int count = parts.length > 1 ? int.parse(parts[1]) : 1;
                state.inventory.add(parts[0], count);
            }
            state.flags.clear();
            foreach (string f in kf.get_string_list("state", "flags")) {
                state.flags.add(f);
            }
            state.used_triggers.clear();
            foreach (string t in kf.get_string_list("state", "used_triggers")) {
                state.used_triggers.add(t);
            }
            state.vars.clear();
            if (kf.has_group("vars")) {
                foreach (string key in kf.get_keys("vars")) {
                    state.set_var(key, kf.get_double("vars", key));
                }
            }

            // Map, without its on-load script
            world.load_map(kf.get_string("player", "map"), null, false);

            // NPCs as they were when saving
            world.npcs.clear();
            foreach (string id in kf.get_string_list("map", "npcs")) {
                string group = "npc:" + id;
                try {
                    var npc = world.spawn_npc(id, kf.get_string(group, "sprite"));
                    npc.display_name = kf.get_string(group, "display_name");
                    npc.set_feet(Utils.Math.Vector2((float) kf.get_double(group, "x"), (float) kf.get_double(group, "y")));
                    npc.facing = Direction.from_string(kf.get_string(group, "facing")) ?? Direction.DOWN;
                    string script = kf.get_string(group, "script");
                    npc.script = script.length > 0 ? script : (string?) null;
                } catch (Error e) {
                    Debug.error("Save: NPC `%s`: %s".printf(id, e.message));
                }
            }

            // Player
            var player = world.player;
            player.set_feet(Utils.Math.Vector2((float) kf.get_double("player", "x"), (float) kf.get_double("player", "y")));
            player.facing = Direction.from_string(kf.get_string("player", "facing")) ?? Direction.DOWN;
            player.health = kf.get_integer("player", "health");
            player.blocked = kf.get_boolean("player", "blocked");
            if (kf.get_boolean("player", "fallen")) {
                player.set_fallen();
            }

            world.reset_triggers_inside();
            Debug.info("Game loaded from " + path());
        }
    }
}
