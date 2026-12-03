using Carol.Utils;
using Carol.Utils.Render;
using Carol.Utils.Math;
using Carol.Utils.Assets;
using Carol.Characters;
using Carol.Maps;
using Carol.Scripting;
using Carol.Ui;

namespace Carol.Gameplay {

    public const string START_MAP = "yellow_town_01";

    /** The running game: current map, characters, story state, scripts and in-game UI. */
    public class World : Object {
        public Renderer renderer { get; private set; }
        public Camera camera { get; private set; default = new Camera(); }
        public Map? map { get; private set; default = null; }
        public Player player { get; private set; }
        public Gee.ArrayList<Npc> npcs { get; private set; default = new Gee.ArrayList<Npc>(); }
        public GameState state { get; private set; default = new GameState(); }

        public DialogBox dialog { get; private set; default = new DialogBox(); }
        public Effects effects { get; private set; default = new Effects(); }
        public Toast toast { get; private set; default = new Toast(); }
        public ScriptRunner scripts { get; private set; }

        public bool debug_draw = false;
        /** Debug test mode: requests from tests/*.lua handled by GameScreen. */
        public bool quit_requested = false;
        public string? screenshot_path = null;
        public MapPath? debug_path = null;

        /** Triggers the player currently stands in (they fire on entering). */
        private Gee.HashSet<string> triggers_inside = new Gee.HashSet<string>();

        public World(Renderer renderer) throws AssetError {
            this.renderer = renderer;
            player = new Player(renderer);
            scripts = new ScriptRunner(this);
        }

        public static bool map_exists(string name) {
            return FileUtils.test(get_asset_path("tmx/" + name + ".tmx"), FileTest.EXISTS);
        }

        /** True while a cutscene or dialog owns the input. */
        public bool input_locked {
            get { return scripts.is_blocking || dialog.is_open; }
        }

        // ---------------------------------------------------------------- //
        //  Maps
        // ---------------------------------------------------------------- //

        /**
         * Loads a map, spawns its NPCs and places the player at `spawn`
         * (or the `default`/first spawn point). Runs `scripts/on_load/<map>.lua`
         * unless `run_on_load` is false (loading a save).
         */
        public void load_map(string name, string? spawn = null, bool run_on_load = true) throws AssetError {
            var new_map = new Map(renderer, name);
            map = new_map;
            debug_path = null;
            player.stop();

            npcs.clear();
            foreach (var o in new_map.objects_of(ObjectKind.NPC)) {
                try {
                    var npc = spawn_npc(o.name, o.sprite);
                    npc.set_feet(o.anchor());
                    npc.script = o.script ?? (ScriptRunner.script_exists(o.name) ? o.name : (string?) null);
                    if (o.display_name != null) {
                        npc.display_name = (!) o.display_name;
                    }
                    if (o.facing != null) {
                        npc.facing = Direction.from_string((!) o.facing) ?? Direction.DOWN;
                    }
                } catch (AssetError e) {
                    Debug.error("NPC `%s`: %s".printf(o.name, e.message));
                }
            }

            MapObject? spawn_point = null;
            if (spawn != null) {
                spawn_point = new_map.find_object(ObjectKind.SPAWN, (!) spawn);
                if (spawn_point == null) {
                    Debug.warn("Map `%s` has no spawn `%s`".printf(name, (!) spawn));
                }
            }
            if (spawn_point == null) {
                spawn_point = new_map.find_object(ObjectKind.SPAWN, "default");
            }
            if (spawn_point == null) {
                var spawns = new_map.objects_of(ObjectKind.SPAWN);
                if (spawns.size > 0) {
                    spawn_point = spawns[0];
                }
            }

            if (spawn_point != null) {
                player.set_feet(((!) spawn_point).anchor());
                if (((!) spawn_point).facing != null) {
                    player.facing = Direction.from_string((!) ((!) spawn_point).facing) ?? player.facing;
                }
            } else {
                Debug.warn("Map `%s` has no spawn point".printf(name));
                player.set_feet(new_map.tile_center(MapCoord(1, 1)));
            }

            reset_triggers_inside();
            camera.follow(player.feet, new_map.pixel_width, new_map.pixel_height);
            Debug.info("Loaded map `%s`".printf(name));

            if (run_on_load && ScriptRunner.script_exists("on_load/" + name)) {
                scripts.run("on_load/" + name);
            }
        }

        /** Marks triggers under the player as already entered, so they don't fire on spawn. */
        public void reset_triggers_inside() {
            triggers_inside.clear();
            if (map == null) {
                return;
            }
            foreach (var t in ((!) map).objects_of(ObjectKind.TRIGGER)) {
                if (t.rect.contains(player.feet)) {
                    triggers_inside.add(t.name);
                }
            }
        }

        // ---------------------------------------------------------------- //
        //  Characters
        // ---------------------------------------------------------------- //

        public Character? find_character(string id) {
            if (id == "player") {
                return player;
            }
            return find_npc(id);
        }

        public Npc? find_npc(string id) {
            foreach (var npc in npcs) {
                if (npc.id == id) {
                    return npc;
                }
            }
            return null;
        }

        public Npc spawn_npc(string id, string? sprite) throws AssetError {
            var npc = new Npc(renderer, id, sprite);
            npcs.add(npc);
            return npc;
        }

        public bool remove_npc(string id) {
            var npc = find_npc(id);
            if (npc == null) {
                return false;
            }
            npcs.remove((!) npc);
            return true;
        }

        /** The name shown in dialogs for a character id (or the id itself). */
        public string display_name(string id) {
            Character? c = find_character(id);
            return c != null ? ((!) c).display_name : id;
        }

        public MapPath? path_to(Character c, MapCoord target) {
            if (map == null) {
                return null;
            }
            return ((!) map).find_path(c.tile((!) map), target);
        }

        private bool overlaps_npc(Rect r) {
            foreach (var npc in npcs) {
                if (npc.hitbox.intersects(r)) {
                    return true;
                }
            }
            return false;
        }

        // ---------------------------------------------------------------- //
        //  Update
        // ---------------------------------------------------------------- //

        public void update(float dt) {
            if (map == null) {
                return;
            }
            var m = (!) map;

            effects.update(dt);
            dialog.update(dt);
            toast.update(dt);
            scripts.update(dt);

            // A script may have changed the map
            m = (!) map;

            player.update_player(dt, m, !input_locked, overlaps_npc);
            foreach (var npc in npcs) {
                npc.update(dt, m);
            }

            if (!input_locked) {
                check_triggers(m);
            }

            camera.follow(player.feet, m.pixel_width, m.pixel_height);
        }

        private void check_triggers(Map m) {
            foreach (var t in m.objects_of(ObjectKind.TRIGGER)) {
                bool inside = t.rect.contains(player.feet);

                if (!inside) {
                    triggers_inside.remove(t.name);
                    continue;
                }
                if (triggers_inside.contains(t.name)) {
                    continue;
                }
                triggers_inside.add(t.name);

                string key = m.name + "/" + t.name;
                if (t.once && state.used_triggers.contains(key)) {
                    continue;
                }
                if (t.once) {
                    state.used_triggers.add(key);
                }

                scripts.run(t.script_name());
                return; // One trigger per frame
            }
        }

        /** Confirm key: talk to the NPC or use the object in front of the player. */
        public void interact() {
            if (map == null || input_locked || player.blocked || player.lay_status != LayStatus.STANDING) {
                return;
            }

            Vector2 point = player.interaction_point();

            foreach (var npc in npcs) {
                if (npc.hitbox.expand(6).contains(point)) {
                    if (npc.script != null && !npc.is_following) {
                        npc.face_towards(player.feet);
                        scripts.run((!) npc.script);
                    }
                    return;
                }
            }

            var probe = Rect(point.x - 4, point.y - 4, 8, 8);
            foreach (var o in ((!) map).objects_of(ObjectKind.INTERACTIVE)) {
                if (o.rect.intersects(probe)) {
                    scripts.run(o.script_name());
                    return;
                }
            }
        }

        // ---------------------------------------------------------------- //
        //  Render
        // ---------------------------------------------------------------- //

        public void render(float dt) {
            if (map == null) {
                return;
            }
            var m = (!) map;

            camera.begin(renderer);

            m.render_layer(renderer, camera, BACKGROUND_LAYER);
            m.render_layer(renderer, camera, COLLISION_LAYER);

            // Characters sorted by feet so the lower one is drawn in front
            var characters = new Gee.ArrayList<Character>();
            characters.add(player);
            characters.add_all(npcs);
            characters.sort((a, b) => {
                float ay = a.feet.y, by = b.feet.y;
                return ay < by ? -1 : (ay > by ? 1 : 0);
            });

            foreach (var c in characters) {
                try {
                    c.render(renderer, camera, dt);
                } catch (AssetError e) {
                    Debug.error(e.message);
                }
            }

            m.render_layer(renderer, camera, UPPER_LAYER);

            if (debug_draw) {
                m.render_debug(renderer, camera);
                foreach (var c in characters) {
                    c.render_debug(renderer, camera, c == player ? Color(255, 0, 0) : Color(0, 255, 0));
                }
                if (debug_path != null) {
                    ((!) debug_path).render_debug(renderer, camera, m);
                }
            }

            camera.end(renderer);

            effects.render_background(renderer);
            effects.render_fade(renderer);
            dialog.render(renderer);

            if (debug_draw) {
                MapCoord t = player.tile(m);
                renderer.text_shadow(8, 8, "%s  tile %d,%d  scripts:%s".printf(
                    m.name, t.x, t.y, scripts.is_running ? "running" : "idle"
                ), 1.5f, Color(255, 255, 0));
            }
        }
    }
}
