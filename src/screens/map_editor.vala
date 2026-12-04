using SDL.Events;

using Carol.Utils;
using Carol.Utils.Render;
using Carol.Utils.Math;
using Carol.Utils.Input;
using Carol.Gameplay;
using Carol.Maps;
using Carol.Ui;

namespace Carol.Screens {
    private enum EditorTool {
        PEN,
        ERASE,
        PAN
    }

    private enum PromptKind {
        NONE,
        NEW_MAP_NAME,
        NEW_MAP_SIZE,
        NEW_OBJECT,
        NAME,
        SCRIPT,
        SPRITE,
        LABEL
    }

    private class TileChange {
        public string layer;
        public MapCoord at;
        public uint old_gid;

        public TileChange(string layer, MapCoord at, uint old_gid) {
            this.layer = layer;
            this.at = at;
            this.old_gid = old_gid;
        }
    }

    private class EditorButton {
        public Rect rect;
        public string label;
        public int id;
        public bool active;
        public bool enabled = true;

        public EditorButton(Rect rect, string label, int id, bool active = false) {
            this.rect = rect;
            this.label = label;
            this.id = id;
            this.active = active;
        }
    }

    // Tile and object editor for Tiled maps. Saves to the override folder
    // (Documents/Carol/tmx), so maps can be made and tried on the phone.
    public class MapEditorScreen : Screen {
        private const float BAR_H = 30;
        private const float PANEL_W = 236;
        private const float ROW_H = 30;
        private const float PALETTE_CELL = 32;
        private const string OBJECTS = "Objects";
        private const float[] ZOOMS = { 0.5f, 1.0f, 2.0f };

        private const int B_BG = 0;
        private const int B_COL = 1;
        private const int B_UP = 2;
        private const int B_OBJ = 3;
        private const int B_PEN = 4;
        private const int B_ERASE = 5;
        private const int B_PAN = 6;
        private const int B_TILE = 7;
        private const int B_UNDO = 8;
        private const int B_ZOOM = 9;
        private const int B_START = 10;
        private const int B_SAVE = 11;
        private const int B_PLAY = 12;
        private const int B_EXIT = 13;

        private const int P_NAME = 100;
        private const int P_TYPE = 101;
        private const int P_FACING = 102;
        private const int P_SCRIPT = 103;
        private const int P_SPRITE = 104;
        private const int P_LABEL = 105;
        private const int P_ONCE = 106;
        private const int P_W_LESS = 107;
        private const int P_W_MORE = 108;
        private const int P_H_LESS = 109;
        private const int P_H_MORE = 110;
        private const int P_DELETE = 111;
        private const int P_CLOSE = 112;

        private const int A_NPC = 200;
        private const int A_SPAWN = 201;
        private const int A_TRIGGER = 202;
        private const int A_OBJECT = 203;
        private const int A_CANCEL = 204;

        private const int L_NEW = 300;
        private const int L_BACK = 301;
        private const int L_MAP = 400;

        private CarolGame game;
        private Renderer renderer;
        private string? map_name;
        private Map? map = null;
        private Camera camera = new Camera();
        private int zoom_index = 1;

        private string layer = BACKGROUND_LAYER;
        private EditorTool tool = EditorTool.PEN;
        private uint gid = 1;
        private bool palette_open = false;
        private float palette_scroll = 0;
        private bool dirty = false;
        private bool exit_armed = false;

        private Gee.ArrayList<Gee.ArrayList<TileChange>> undo = new Gee.ArrayList<Gee.ArrayList<TileChange>>();
        private Gee.ArrayList<TileChange>? stroke = null;

        private MapObject? selected = null;
        private bool add_menu = false;
        private MapCoord add_tile = MapCoord(0, 0);
        private ObjectKind pending_kind = ObjectKind.NPC;

        private bool pointer_down = false;
        private bool dragged = false;
        private bool panning = false;
        private bool moving_object = false;
        private Vector2 down_at = Vector2.ZERO;
        private Vector2 last = Vector2.ZERO;
        private Vector2 grab_offset = Vector2.ZERO;

        private string[] map_files = {};
        private int list_selected = 0;

        private TextPrompt prompt = new TextPrompt();
        private PromptKind prompt_kind = PromptKind.NONE;
        private string new_map_name = "";
        private Toast toast = new Toast();

        public MapEditorScreen(CarolGame game, string? map_name) {
            this.game = game;
            this.renderer = game.renderer;
            this.map_name = map_name;
        }

        public override void init() {
            Input.touch_overlay = false;
            if (map_name != null) {
                open_map((!) map_name);
            } else {
                refresh_list();
            }
        }

        public override void shutdown() {
            prompt.close();
            Input.touch_overlay = true;
        }

        #if DEBUG
        private EditorDriver? driver = null;
        #endif

        public override void update(float dt) {
            toast.update(dt);
            #if DEBUG
            if (driver == null) {
                driver = EditorDriver.from_env(game);
            }
            if (driver != null) {
                ((!) driver).update(dt);
            }
            #endif
        }

        // Map list

        private void refresh_list() {
            string[] names = {};
            foreach (string f in Vfs.list("tmx", ".tmx")) {
                names += f.substring(0, f.length - 4);
            }
            map_files = names;
            list_selected = 0;
        }

        private Gee.List<EditorButton> list_buttons() {
            var list = new Gee.ArrayList<EditorButton>();
            float y = 90;
            for (int i = 0; i < map_files.length; i++) {
                list.add(new EditorButton(Rect(170, y, 300, ROW_H), map_files[i], L_MAP + i, i == list_selected));
                y += ROW_H + 6;
            }
            list.add(new EditorButton(Rect(170, y + 10, 300, ROW_H), "+ New map", L_NEW, list_selected == map_files.length));
            list.add(new EditorButton(Rect(170, y + 10 + ROW_H + 6, 300, ROW_H), "Back", L_BACK, list_selected == map_files.length + 1));
            return list;
        }

        private void list_choose(int id) {
            if (id == L_NEW) {
                ask(PromptKind.NEW_MAP_NAME, "New map name (a-z, 0-9, _)", "");
            } else if (id == L_BACK) {
                game.set_screen(new MainMenuScreen(game));
            } else if (id >= L_MAP) {
                open_map(map_files[id - L_MAP]);
            }
        }

        private void open_map(string name) {
            try {
                var m = new Map(renderer, name);
                map = m;
                map_name = name;
                undo.clear();
                selected = null;
                dirty = false;
                if (!m.has_layer(layer)) {
                    layer = OBJECTS;
                }
                camera.zoom = ZOOMS[zoom_index];
                camera.position = Vector2(
                    m.pixel_width / 2 - camera.view_width / 2,
                    m.pixel_height / 2 - camera.view_height / 2
                );
            } catch (Error e) {
                toast.show("Cannot open " + name);
                Debug.error("Map editor: " + e.message);
                map = null;
                refresh_list();
            }
        }

        private static bool valid_name(string name) {
            return Regex.match_simple("^[a-z0-9_]+$", name);
        }

        private void create_map(string name, int w, int h) {
            string? root = Vfs.override_root();
            if (root == null) {
                toast.show("No override folder");
                return;
            }
            string path = Path.build_filename((!) root, "tmx", name + ".tmx");
            try {
                DirUtils.create_with_parents(Path.get_dirname(path), 0755);
                FileUtils.set_contents(path, Map.new_tmx(w, h, 1));
            } catch (Error e) {
                toast.show("Cannot create the map");
                Debug.error("Map editor: " + e.message);
                return;
            }
            layer = BACKGROUND_LAYER;
            open_map(name);
        }

        // Prompts

        private void ask(PromptKind kind, string title, string initial) {
            prompt_kind = kind;
            prompt.open(game.window, title, initial);
        }

        private void prompt_done(string value) {
            string v = value.strip();
            switch (prompt_kind) {
                case PromptKind.NEW_MAP_NAME:
                    if (!valid_name(v)) {
                        toast.show("Use a-z, 0-9 and _");
                        return;
                    }
                    if (Vfs.exists("tmx/" + v + ".tmx")) {
                        toast.show("Map exists");
                        return;
                    }
                    new_map_name = v;
                    ask(PromptKind.NEW_MAP_SIZE, "Size in tiles (WxH)", "30x20");
                    return;

                case PromptKind.NEW_MAP_SIZE:
                    string[] parts = v.down().split("x");
                    int w = parts.length == 2 ? int.parse(parts[0]) : 0;
                    int h = parts.length == 2 ? int.parse(parts[1]) : 0;
                    if (w < 5 || h < 5 || w > 200 || h > 200) {
                        toast.show("From 5x5 to 200x200");
                        return;
                    }
                    create_map(new_map_name, w, h);
                    return;

                case PromptKind.NEW_OBJECT:
                    if (v.length == 0) {
                        return;
                    }
                    add_object(v);
                    return;

                default:
                    break;
            }

            if (selected == null) {
                return;
            }
            var o = (!) selected;
            string? opt = v.length > 0 ? v : (string?) null;
            switch (prompt_kind) {
                case PromptKind.NAME:
                    if (v.length > 0) o.name = v;
                    break;
                case PromptKind.SCRIPT: o.script = opt; break;
                case PromptKind.SPRITE: o.sprite = opt; break;
                case PromptKind.LABEL: o.display_name = opt; break;
                default: break;
            }
            dirty = true;
        }

        // Events

        public override void on_event(Event e) {
            if (prompt.is_open) {
                string text = prompt.text;
                switch (prompt.handle(e)) {
                    case PromptResult.OK:
                        prompt_done(prompt.text.length > 0 ? prompt.text : text);
                        break;
                    case PromptResult.CANCEL:
                        prompt_kind = PromptKind.NONE;
                        break;
                    default:
                        break;
                }
                return;
            }

            if (map == null) {
                on_list_event(e);
                return;
            }

            switch (e.type) {
                case EventType.MOUSE_BUTTON_DOWN:
                    pointer_pressed(Vector2(e.button.x, e.button.y), e.button.button);
                    return;
                case EventType.MOUSE_MOTION:
                    pointer_moved(Vector2(e.motion.x, e.motion.y));
                    return;
                case EventType.MOUSE_BUTTON_UP:
                    pointer_released(Vector2(e.button.x, e.button.y));
                    return;
                case EventType.MOUSE_WHEEL:
                    if (palette_open) {
                        scroll_palette(-e.wheel.y * PALETTE_CELL * 2);
                    } else {
                        set_zoom(zoom_index + (e.wheel.y > 0 ? 1 : -1));
                    }
                    return;
                default:
                    break;
            }

            switch (action_of(e)) {
                case Action.UP: camera.position.y -= 64 / camera.zoom; break;
                case Action.DOWN: camera.position.y += 64 / camera.zoom; break;
                case Action.LEFT: camera.position.x -= 64 / camera.zoom; break;
                case Action.RIGHT: camera.position.x += 64 / camera.zoom; break;
                case Action.CANCEL: back(); break;
                default: break;
            }
        }

        private void on_list_event(Event e) {
            var buttons = list_buttons();
            if (e.type == EventType.MOUSE_BUTTON_DOWN) {
                var p = Vector2(e.button.x, e.button.y);
                foreach (var b in buttons) {
                    if (b.rect.contains(p)) {
                        list_choose(b.id);
                        return;
                    }
                }
                return;
            }
            switch (action_of(e)) {
                case Action.UP:
                    list_selected = mod(list_selected - 1, buttons.size);
                    break;
                case Action.DOWN:
                    list_selected = mod(list_selected + 1, buttons.size);
                    break;
                case Action.CONFIRM:
                    list_choose(buttons[list_selected].id);
                    break;
                case Action.CANCEL:
                    game.set_screen(new MainMenuScreen(game));
                    break;
                default:
                    break;
            }
        }

        private void back() {
            if (palette_open) {
                palette_open = false;
            } else if (add_menu) {
                add_menu = false;
            } else if (selected != null) {
                selected = null;
            } else {
                exit_editor();
            }
        }

        private void exit_editor() {
            if (dirty && !exit_armed) {
                exit_armed = true;
                toast.show("Unsaved! EXIT again to leave");
                return;
            }
            game.set_screen(new MainMenuScreen(game));
        }

        private EditorButton? button_at(Vector2 p) {
            foreach (var b in ui_buttons()) {
                if (b.enabled && b.rect.contains(p)) {
                    return b;
                }
            }
            return null;
        }

        private void pointer_pressed(Vector2 p, int button) {
            EditorButton? b = button_at(p);
            if (b != null) {
                press_button(((!) b).id);
                return;
            }
            if (p.y < BAR_H || (selected != null && layer == OBJECTS && p.x >= VIEW_WIDTH - PANEL_W)) {
                return;
            }

            pointer_down = true;
            dragged = false;
            down_at = p;
            last = p;
            panning = button != 1 || tool == EditorTool.PAN;

            if (palette_open || panning) {
                return;
            }

            var m = (!) map;
            Vector2 world = camera.screen_to_world(p.x, p.y);
            if (layer == OBJECTS) {
                add_menu = false;
                MapObject? hit = object_at(world);
                if (hit != null) {
                    selected = hit;
                    moving_object = true;
                    grab_offset = world.sub(((!) hit).rect.center());
                } else if (selected != null) {
                    selected = null;
                } else {
                    MapCoord t = m.tile_of(world);
                    if (m.in_bounds(t)) {
                        add_tile = t;
                        add_menu = true;
                    }
                }
                return;
            }

            stroke = new Gee.ArrayList<TileChange>();
            paint_at(world);
        }

        private void pointer_moved(Vector2 p) {
            if (!pointer_down) {
                return;
            }
            if (p.sub(down_at).length() > 6) {
                dragged = true;
            }
            Vector2 delta = p.sub(last);
            last = p;

            if (palette_open) {
                scroll_palette(-delta.y);
                return;
            }
            if (panning) {
                camera.position = camera.position.sub(delta.scalar(1.0f / camera.zoom));
                return;
            }

            Vector2 world = camera.screen_to_world(p.x, p.y);
            if (moving_object && selected != null) {
                move_object((!) selected, world.sub(grab_offset));
                return;
            }
            if (stroke != null) {
                paint_at(world);
            }
        }

        private void pointer_released(Vector2 p) {
            if (!pointer_down) {
                return;
            }
            pointer_down = false;

            if (palette_open && !dragged) {
                pick_palette_tile(p);
            }
            if (stroke != null && ((!) stroke).size > 0) {
                undo.add((!) stroke);
                if (undo.size > 100) {
                    undo.remove_at(0);
                }
            }
            stroke = null;
            moving_object = false;
            panning = false;
        }

        // Tiles

        private void paint_at(Vector2 world) {
            var m = (!) map;
            MapCoord c = m.tile_of(world);
            if (!m.in_bounds(c)) {
                return;
            }
            uint new_gid = 0;
            if (tool == EditorTool.PEN) {
                // Any tile marks a wall in the collision layer
                new_gid = layer == COLLISION_LAYER ? 1 : gid;
            }
            uint old_gid = m.get_gid(layer, c);
            if (old_gid == new_gid) {
                return;
            }
            m.set_gid(layer, c, new_gid);
            ((!) stroke).add(new TileChange(layer, c, old_gid));
            dirty = true;
            exit_armed = false;
        }

        private void undo_stroke() {
            if (undo.size == 0) {
                toast.show("Nothing to undo");
                return;
            }
            var last_stroke = undo.remove_at(undo.size - 1);
            for (int i = last_stroke.size - 1; i >= 0; i--) {
                var c = last_stroke[i];
                ((!) map).set_gid(c.layer, c.at, c.old_gid);
            }
            dirty = true;
        }

        private int palette_columns { get { return (int) (VIEW_WIDTH / PALETTE_CELL); } }

        private void scroll_palette(float dy) {
            var m = (!) map;
            int rows = ((int) m.gid_limit + palette_columns - 1) / palette_columns;
            float max = float.max(0, rows * PALETTE_CELL - (VIEW_HEIGHT - BAR_H));
            palette_scroll = float.max(0, float.min(max, palette_scroll + dy));
        }

        private void pick_palette_tile(Vector2 p) {
            int col = (int) (p.x / PALETTE_CELL);
            int row = (int) ((p.y - BAR_H + palette_scroll) / PALETTE_CELL);
            uint picked = (uint) (row * palette_columns + col + 1);
            if (((!) map).is_valid_gid(picked)) {
                gid = picked;
                palette_open = false;
                tool = EditorTool.PEN;
                if (layer == OBJECTS || layer == COLLISION_LAYER) {
                    layer = BACKGROUND_LAYER;
                }
            }
        }

        private void set_zoom(int index) {
            index = index.clamp(0, ZOOMS.length - 1);
            Vector2 center = camera.screen_to_world(VIEW_WIDTH / 2, VIEW_HEIGHT / 2);
            zoom_index = index;
            camera.zoom = ZOOMS[index];
            camera.position = Vector2(center.x - camera.view_width / 2, center.y - camera.view_height / 2);
        }

        // Objects

        private MapObject? object_at(Vector2 world) {
            MapObject? best = null;
            float best_area = float.MAX;
            foreach (var o in ((!) map).objects) {
                Rect r = hit_rect(o);
                float area = r.w * r.h;
                if (r.contains(world) && area < best_area) {
                    best = o;
                    best_area = area;
                }
            }
            return best;
        }

        private Rect hit_rect(MapObject o) {
            if (o.rect.w > 0 && o.rect.h > 0) {
                return o.rect;
            }
            float r = 14 / float.min(camera.zoom, 1);
            return Rect(o.rect.x - r, o.rect.y - r, r * 2, r * 2);
        }

        private void move_object(MapObject o, Vector2 center) {
            var m = (!) map;
            MapCoord t = m.tile_of(center);
            if (o.rect.w > 0 && o.rect.h > 0) {
                // Keep the rectangle aligned to the grid
                float x = GLib.Math.roundf((center.x - o.rect.w / 2) / m.tile_width) * m.tile_width;
                float y = GLib.Math.roundf((center.y - o.rect.h / 2) / m.tile_height) * m.tile_height;
                o.rect = Rect(x, y, o.rect.w, o.rect.h);
            } else {
                Vector2 c = m.tile_center(t);
                o.rect = Rect(c.x, c.y, 0, 0);
            }
            dirty = true;
            exit_armed = false;
        }

        private void add_object(string name) {
            var m = (!) map;
            Rect rect;
            if (pending_kind == ObjectKind.NPC || pending_kind == ObjectKind.SPAWN) {
                Vector2 c = m.tile_center(add_tile);
                rect = Rect(c.x, c.y, 0, 0);
            } else {
                rect = Rect(add_tile.x * m.tile_width, add_tile.y * m.tile_height, m.tile_width, m.tile_height);
            }
            var o = new MapObject(pending_kind, name, rect);
            m.objects.add(o);
            selected = o;
            dirty = true;
            exit_armed = false;
        }

        private static string cycle_facing(string? facing) {
            if (facing == null) {
                return "down";
            }
            switch ((!) facing) {
                case "down": return "left";
                case "left": return "up";
                case "up": return "right";
                default: return "";
            }
        }

        // Buttons

        private void press_button(int id) {
            exit_armed = id == B_EXIT && exit_armed;
            var m = (!) map;
            switch (id) {
                case B_BG: layer = BACKGROUND_LAYER; selected = null; break;
                case B_COL: layer = COLLISION_LAYER; selected = null; break;
                case B_UP: layer = UPPER_LAYER; selected = null; break;
                case B_OBJ: layer = OBJECTS; palette_open = false; break;
                case B_PEN: tool = EditorTool.PEN; break;
                case B_ERASE: tool = EditorTool.ERASE; break;
                case B_PAN: tool = EditorTool.PAN; break;
                case B_TILE: palette_open = !palette_open; add_menu = false; break;
                case B_UNDO: undo_stroke(); break;
                case B_ZOOM: set_zoom((zoom_index + 1) % ZOOMS.length); break;
                case B_START: set_start_map(); break;
                case B_SAVE: save(); break;
                case B_PLAY:
                    if (save()) {
                        game.set_screen(new GameScreen(game, false, map_name));
                    }
                    break;
                case B_EXIT: exit_editor(); break;

                case A_NPC: start_add(ObjectKind.NPC); break;
                case A_SPAWN: start_add(ObjectKind.SPAWN); break;
                case A_TRIGGER: start_add(ObjectKind.TRIGGER); break;
                case A_OBJECT: start_add(ObjectKind.INTERACTIVE); break;
                case A_CANCEL: add_menu = false; break;

                default:
                    if (selected != null) {
                        press_panel(id, (!) selected, m);
                    }
                    break;
            }
        }

        private void start_add(ObjectKind kind) {
            add_menu = false;
            pending_kind = kind;
            string suggestion = "";
            if (kind == ObjectKind.SPAWN && ((!) map).find_object(ObjectKind.SPAWN, "default") == null) {
                suggestion = "default";
            }
            ask(PromptKind.NEW_OBJECT, "Name of the new " + kind.to_string(), suggestion);
        }

        private void press_panel(int id, MapObject o, Map m) {
            switch (id) {
                case P_NAME: ask(PromptKind.NAME, "Name", o.name); return;
                case P_SCRIPT: ask(PromptKind.SCRIPT, "Script (empty: by name)", o.script ?? ""); return;
                case P_SPRITE: ask(PromptKind.SPRITE, "Sprite (empty: anim/<name>.png)", o.sprite ?? ""); return;
                case P_LABEL: ask(PromptKind.LABEL, "Display name", o.display_name ?? ""); return;
                case P_TYPE:
                    o.kind = (ObjectKind) (((int) o.kind + 1) % 4);
                    bool point = o.kind == ObjectKind.NPC || o.kind == ObjectKind.SPAWN;
                    if (point && o.rect.w > 0) {
                        Vector2 c = o.rect.center();
                        o.rect = Rect(c.x, c.y, 0, 0);
                    } else if (!point && o.rect.w <= 0) {
                        MapCoord t = m.tile_of(Vector2(o.rect.x, o.rect.y));
                        o.rect = Rect(t.x * m.tile_width, t.y * m.tile_height, m.tile_width, m.tile_height);
                    }
                    break;
                case P_FACING:
                    string f = cycle_facing(o.facing);
                    o.facing = f.length > 0 ? f : (string?) null;
                    break;
                case P_ONCE: o.once = !o.once; break;
                case P_W_LESS: if (o.rect.w > m.tile_width) o.rect.w -= m.tile_width; break;
                case P_W_MORE: o.rect.w += m.tile_width; break;
                case P_H_LESS: if (o.rect.h > m.tile_height) o.rect.h -= m.tile_height; break;
                case P_H_MORE: o.rect.h += m.tile_height; break;
                case P_DELETE:
                    m.objects.remove(o);
                    selected = null;
                    break;
                case P_CLOSE:
                    selected = null;
                    return;
                default:
                    return;
            }
            dirty = true;
        }

        private Gee.List<EditorButton> ui_buttons() {
            var list = new Gee.ArrayList<EditorButton>();
            var m = (!) map;

            string[] labels = { "BG", "COL", "UP", "OBJ", "PEN", "ERAS", "PAN", "TILE", "UNDO", "ZOOM", "STRT", "SAVE", "PLAY", "EXIT" };
            float w = (float) VIEW_WIDTH / labels.length;
            for (int i = 0; i < labels.length; i++) {
                var b = new EditorButton(Rect(i * w, 0, w - 1, BAR_H), labels[i], i);
                switch (i) {
                    case B_BG: b.active = layer == BACKGROUND_LAYER; b.enabled = m.has_layer(BACKGROUND_LAYER); break;
                    case B_COL: b.active = layer == COLLISION_LAYER; b.enabled = m.has_layer(COLLISION_LAYER); break;
                    case B_UP: b.active = layer == UPPER_LAYER; b.enabled = m.has_layer(UPPER_LAYER); break;
                    case B_OBJ: b.active = layer == OBJECTS; break;
                    case B_PEN: b.active = tool == EditorTool.PEN; break;
                    case B_ERASE: b.active = tool == EditorTool.ERASE; break;
                    case B_PAN: b.active = tool == EditorTool.PAN; break;
                    case B_TILE: b.active = palette_open; break;
                    case B_SAVE: b.active = dirty; break;
                    default: break;
                }
                list.add(b);
            }

            if (add_menu) {
                string[] add = { "NPC", "SPAWN", "TRIGGER", "OBJECT", "CANCEL" };
                float aw = 110;
                float x0 = (VIEW_WIDTH - aw * add.length) / 2;
                for (int i = 0; i < add.length; i++) {
                    list.add(new EditorButton(Rect(x0 + i * aw, VIEW_HEIGHT - 44, aw - 4, 36), add[i], A_NPC + i));
                }
            }

            if (selected != null && layer == OBJECTS) {
                var o = (!) selected;
                float x = VIEW_WIDTH - PANEL_W + 6;
                float y = BAR_H + 8;
                float pw = PANEL_W - 12;
                bool area = o.kind == ObjectKind.TRIGGER || o.kind == ObjectKind.INTERACTIVE;

                list.add(new EditorButton(Rect(x, y, pw, ROW_H - 2), "name: " + o.name, P_NAME)); y += ROW_H;
                list.add(new EditorButton(Rect(x, y, pw, ROW_H - 2), "type: " + o.kind.to_string(), P_TYPE)); y += ROW_H;
                if (o.kind == ObjectKind.NPC || o.kind == ObjectKind.SPAWN) {
                    list.add(new EditorButton(Rect(x, y, pw, ROW_H - 2), "facing: " + or_dash(o.facing), P_FACING)); y += ROW_H;
                }
                if (o.kind != ObjectKind.SPAWN) {
                    list.add(new EditorButton(Rect(x, y, pw, ROW_H - 2), "script: " + or_dash(o.script), P_SCRIPT)); y += ROW_H;
                }
                if (o.kind == ObjectKind.NPC) {
                    list.add(new EditorButton(Rect(x, y, pw, ROW_H - 2), "sprite: " + or_dash(o.sprite), P_SPRITE)); y += ROW_H;
                    list.add(new EditorButton(Rect(x, y, pw, ROW_H - 2), "label: " + or_dash(o.display_name), P_LABEL)); y += ROW_H;
                }
                if (area) {
                    list.add(new EditorButton(Rect(x, y, pw, ROW_H - 2), "once: " + (o.once ? "yes" : "no"), P_ONCE)); y += ROW_H;
                    float qw = pw / 4;
                    string[] size = { "W-", "W+", "H-", "H+" };
                    for (int i = 0; i < 4; i++) {
                        list.add(new EditorButton(Rect(x + i * qw, y, qw - 2, ROW_H - 2), size[i], P_W_LESS + i));
                    }
                    y += ROW_H;
                }
                y += 6;
                list.add(new EditorButton(Rect(x, y, pw / 2 - 2, ROW_H - 2), "DELETE", P_DELETE));
                list.add(new EditorButton(Rect(x + pw / 2, y, pw / 2, ROW_H - 2), "CLOSE", P_CLOSE));
            }
            return list;
        }

        // Files

        private bool save() {
            string? root = Vfs.override_root();
            if (root == null || map == null) {
                toast.show("No override folder");
                return false;
            }
            string path = Path.build_filename((!) root, "tmx", (!) map_name + ".tmx");
            try {
                DirUtils.create_with_parents(Path.get_dirname(path), 0755);
                FileUtils.set_contents(path, ((!) map).to_tmx());
            } catch (Error e) {
                toast.show("Save failed!");
                Debug.error("Map editor: " + e.message);
                return false;
            }
            dirty = false;
            exit_armed = false;
            toast.show("Saved");
            Debug.info("Map saved to " + path);
            return true;
        }

        private void set_start_map() {
            string? root = Vfs.override_root();
            if (root == null) {
                toast.show("No override folder");
                return;
            }
            try {
                DirUtils.create_with_parents((!) root, 0755);
                FileUtils.set_contents(Path.build_filename((!) root, START_MAP_FILE), (!) map_name + "\n");
                toast.show("New game starts here");
            } catch (Error e) {
                toast.show("Cannot write " + START_MAP_FILE);
            }
        }

        // Rendering

        public override void render(float dt) {
            if (map == null) {
                render_list();
            } else {
                render_map((!) map);
                foreach (var b in ui_buttons()) {
                    draw_button(b);
                }
                render_status((!) map);
            }
            prompt.render(renderer);
            toast.render(renderer);
        }

        private void render_list() {
            string title = "Map editor";
            renderer.text_shadow((VIEW_WIDTH - Renderer.text_width(title, 3)) / 2, 30, title, 3);
            foreach (var b in list_buttons()) {
                draw_button(b);
            }
            string? root = Vfs.override_root();
            string where = "Saves to " + or_dash(root) + "/tmx";
            renderer.text(10, VIEW_HEIGHT - 20, where, 1, Color(150, 150, 170));
        }

        private void render_map(Map m) {
            camera.begin(renderer);
            m.render_layer(renderer, camera, BACKGROUND_LAYER);
            m.render_layer(renderer, camera, UPPER_LAYER);

            int x0 = int.max(0, (int) (camera.position.x / m.tile_width));
            int y0 = int.max(0, (int) (camera.position.y / m.tile_height));
            int x1 = int.min(m.width - 1, (int) ((camera.position.x + camera.view_width) / m.tile_width));
            int y1 = int.min(m.height - 1, (int) ((camera.position.y + camera.view_height) / m.tile_height));
            uint8 wall_alpha = layer == COLLISION_LAYER ? 120 : 35;
            for (int y = y0; y <= y1; y++) {
                for (int x = x0; x <= x1; x++) {
                    var cell = camera.rect_to_view(Rect(x * m.tile_width, y * m.tile_height, m.tile_width, m.tile_height));
                    if (m.get_gid(COLLISION_LAYER, MapCoord(x, y)) != 0) {
                        renderer.fill_rect(cell, Color(220, 30, 30, wall_alpha));
                    }
                    if (camera.zoom >= 1 && layer != OBJECTS) {
                        renderer.draw_rect(cell, Color(0, 0, 0, 35));
                    }
                }
            }
            renderer.draw_rect(camera.rect_to_view(Rect(0, 0, m.pixel_width, m.pixel_height)), Color(255, 255, 255, 120));

            foreach (var o in m.objects) {
                Color c = object_color(o.kind);
                uint8 alpha = layer == OBJECTS ? 255 : 110;
                var r = camera.rect_to_view(hit_rect(o));
                renderer.fill_rect(r, c.with_alpha(alpha / 4));
                renderer.draw_rect(r, c.with_alpha(alpha));
                if (o == selected) {
                    renderer.draw_rect(r.expand(2), Color(255, 255, 255));
                }
            }

            if (add_menu) {
                var r = camera.rect_to_view(Rect(add_tile.x * m.tile_width, add_tile.y * m.tile_height, m.tile_width, m.tile_height));
                renderer.draw_rect(r, Color(255, 255, 255));
            }
            camera.end(renderer);

            foreach (var o in m.objects) {
                Vector2 v = camera.to_view(Vector2(o.rect.x, o.rect.y)).scalar(camera.zoom);
                if (o.rect.w <= 0) {
                    v.y += 16;
                    v.x -= Renderer.text_width(o.name, 1) / 2;
                } else {
                    v.y -= 10;
                }
                renderer.text_shadow(v.x, v.y, o.name, 1, object_color(o.kind));
            }

            if (palette_open) {
                render_palette(m);
            }
        }

        private void render_palette(Map m) {
            renderer.fill_rect(Rect(0, BAR_H, VIEW_WIDTH, VIEW_HEIGHT - BAR_H), Color(10, 10, 20, 240));
            int cols = palette_columns;
            for (uint g = 1; g < m.gid_limit; g++) {
                int i = (int) g - 1;
                float x = (i % cols) * PALETTE_CELL;
                float y = BAR_H + (i / cols) * PALETTE_CELL - palette_scroll;
                if (y + PALETTE_CELL < BAR_H || y > VIEW_HEIGHT) {
                    continue;
                }
                var cell = Rect(x, y, PALETTE_CELL, PALETTE_CELL);
                m.draw_tile(renderer, g, cell);
                if (g == gid) {
                    renderer.draw_rect(cell, Color(255, 220, 120));
                    renderer.draw_rect(cell.expand(-1), Color(255, 220, 120));
                }
            }
        }

        private void render_status(Map m) {
            string layer_name = layer;
            string status = "%s %dx%d  %s  tile %u%s".printf(
                (!) map_name, m.width, m.height, layer_name, gid, dirty ? "  *unsaved" : ""
            );
            var bg = Rect(0, VIEW_HEIGHT - 16, Renderer.text_width(status, 1) + 12, 16);
            if (!add_menu) {
                renderer.fill_rect(bg, Color(0, 0, 0, 170));
                renderer.text(6, VIEW_HEIGHT - 12, status, 1, Color(220, 220, 220));
            }
            // Current tile in the TILE button
            float w = (float) VIEW_WIDTH / 14;
            if (!palette_open) {
                m.draw_tile(renderer, gid, Rect(B_TILE * w + w - 15, 2, 12, 12));
            }
        }

        private void draw_button(EditorButton b) {
            Color bg = b.active ? Color(90, 80, 40, 235) : Color(30, 30, 50, 225);
            renderer.fill_rect(b.rect, bg);
            renderer.draw_rect(b.rect, b.active ? Color(255, 220, 120) : Color(110, 110, 140));
            float scale = 1.5f;
            // Shrink the text to fit, cut it only as a last resort
            while (scale > 1.0f && Renderer.text_width(b.label, scale) > b.rect.w - 8) {
                scale -= 0.25f;
            }
            string label = b.label;
            int max_chars = (int) ((b.rect.w - 8) / (GLYPH * scale));
            if (label.char_count() > max_chars) {
                label = label.substring(0, label.index_of_nth_char(int.max(0, max_chars - 1))) + "~";
            }
            float tw = Renderer.text_width(label, scale);
            // Property rows are left-aligned, the rest centered
            float x = b.label.contains(": ") ? b.rect.x + 8 : b.rect.x + (b.rect.w - tw) / 2;
            Color fg = b.enabled ? Color(235, 235, 235) : Color(100, 100, 100);
            renderer.text(x, b.rect.y + (b.rect.h - GLYPH * scale) / 2, label, scale, fg);
        }

        private static string or_dash(string? s) {
            return s != null ? (!) s : "-";
        }

        private static Color object_color(ObjectKind kind) {
            switch (kind) {
                case ObjectKind.TRIGGER: return Color(255, 200, 0);
                case ObjectKind.INTERACTIVE: return Color(0, 220, 120);
                case ObjectKind.SPAWN: return Color(220, 0, 220);
                default: return Color(0, 200, 255);
            }
        }
    }
}
