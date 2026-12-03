using Carol.Utils;
using Carol.Utils.Render;
using Carol.Utils.Assets;
using Carol.Utils.Math;

namespace Carol.Maps {
    public const string BACKGROUND_LAYER = "Background";
    public const string COLLISION_LAYER = "Collision";
    public const string UPPER_LAYER = "Upper";

    public class Map {
        private static unowned Renderer? static_renderer;

        public string name { get; private set; }
        public Gee.ArrayList<MapObject> objects { get; private set; }

        public int width { get; private set; }
        public int height { get; private set; }
        public int tile_width { get; private set; }
        public int tile_height { get; private set; }
        public float pixel_width { get { return width * tile_width; } }
        public float pixel_height { get { return height * tile_height; } }

        private Tmx.ResourceManager? resources;
        private Tmx.Map? tmx_holder;
        private unowned Tmx.Map tmx { get { return (!) tmx_holder; } }
        private bool[] solid;

        // Folder that relative image paths of the tileset being parsed are resolved against
        private static string image_dir = "";

        public Map(Renderer renderer, string name) throws AssetError {
            this.name = name;
            static_renderer = renderer;

            // Only tmx_load() sets these defaults; the buffer API needs them too
            Tmx.alloc_func = (address, len) => { return GLib.realloc(address, len); };
            Tmx.free_func = (address) => GLib.free(address);
            Tmx.img_load_func = (img_path) => {
                string rel = Vfs.exists(img_path) ? img_path : normalize_path(Path.build_filename(image_dir, img_path));
                SDL.Surface.Surface? surface = load_png_asset(rel);
                if (surface == null) {
                    Debug.error("Cannot load tileset image: " + rel);
                    return null;
                }
                SDL.Render.Texture? texture = SDL.Render.create_texture_from_surface(
                    ((!) static_renderer).sdl,
                    (!) surface
                );

                if (texture != null) {
                    SDL.Render.set_texture_scale_mode(
                        (!) texture,
                        TextureFilter.NEAREST.to_scale_mode()
                    );
                }

                SDL.Surface.destroy_surface((!) surface);
                return (void*) texture;
            };
            Tmx.img_free_func = (texture) => {
                if (texture != null) {
                    SDL.Render.destroy_texture((SDL.Render.Texture*) texture);
                }
            };

            string path = "tmx/" + name + ".tmx";
            string? text = Vfs.read_text(path);
            if (text == null) {
                throw AssetError.asset_not_exist(path);
            }

            // libtmx opens external tilesets with fopen, which can't see inside
            // the APK, so they are read here and handed over from memory.
            var rc = new Tmx.ResourceManager();
            try {
                var tileset_ref = new Regex("<tileset[^>]*\\ssource=\"([^\"]+)\"");
                MatchInfo match;
                tileset_ref.match((!) text, 0, out match);
                while (match.matches()) {
                    string source = (!) match.fetch(1);
                    string tsx_path = normalize_path(Path.build_filename("tmx", source));
                    string? tsx = Vfs.read_text(tsx_path);
                    if (tsx == null) {
                        throw AssetError.asset_not_exist(tsx_path);
                    }
                    image_dir = Path.get_dirname(tsx_path);
                    rc.load_tileset_buffer((!) tsx, ((!) tsx).length, source);
                    match.next();
                }
            } catch (RegexError e) {
                assert_not_reached();
            }

            image_dir = "tmx";
            Tmx.Map? maybe_map = rc.load_buffer_vpath((!) text, ((!) text).length, path);
            if (maybe_map == null) {
                throw AssetError.invalid_tmx_map(path);
            }
            tmx_holder = (owned) maybe_map;
            resources = (owned) rc;

            width = (int) tmx.width;
            height = (int) tmx.height;
            tile_width = (int) tmx.tile_width;
            tile_height = (int) tmx.tile_height;

            build_collision();
            objects = load_objects();
        }

        ~Map() {
            // The map references tilesets owned by the resource manager
            tmx_holder = null;
            resources = null;
        }

        private static string normalize_path(string path) {
            var parts = new Gee.ArrayList<string>();
            foreach (string part in path.split("/")) {
                if (part == "" || part == ".") {
                    continue;
                }
                if (part == ".." && parts.size > 0 && parts.last() != "..") {
                    parts.remove_at(parts.size - 1);
                } else {
                    parts.add(part);
                }
            }
            return string.joinv("/", parts.to_array());
        }

        private void build_collision() {
            solid = new bool[width * height];

            unowned Tmx.Layer? layer = tmx.find_layer_by_name(COLLISION_LAYER);
            if (layer == null || ((!) layer).type != Tmx.LayerType.LAYER) {
                Debug.warn("Map `%s` has no `%s` tile layer".printf(name, COLLISION_LAYER));
                return;
            }

            unowned var l = (!) layer;
            for (int i = 0; i < width * height; i++) {
                uint gid = l.content_gids[i] & Tmx.FLIP_BITS_REMOVAL;
                solid[i] = gid != 0 && gid < tmx.tilecount && tmx.tiles[gid] != null;
            }
        }

        public bool in_bounds(MapCoord c) {
            return c.x >= 0 && c.y >= 0 && c.x < width && c.y < height;
        }

        public bool is_solid_tile(MapCoord c) {
            if (!in_bounds(c)) {
                return true;
            }
            return solid[c.y * width + c.x];
        }

        public bool is_solid_at(Vector2 world) {
            if (world.x < 0 || world.y < 0) {
                return true;
            }
            return is_solid_tile(tile_of(world));
        }

        public bool is_rect_free(Rect r) {
            // Rect corners; the hitbox is smaller than a tile so corners suffice
            float right = r.x + r.w - 0.01f;
            float bottom = r.y + r.h - 0.01f;
            return !is_solid_at(Vector2(r.x, r.y))
                && !is_solid_at(Vector2(right, r.y))
                && !is_solid_at(Vector2(r.x, bottom))
                && !is_solid_at(Vector2(right, bottom));
        }

        public MapCoord tile_of(Vector2 world) {
            return MapCoord(
                (int) GLib.Math.floorf(world.x / tile_width),
                (int) GLib.Math.floorf(world.y / tile_height)
            );
        }

        public Vector2 tile_center(MapCoord c) {
            return Vector2(
                c.x * tile_width + tile_width / 2.0f,
                c.y * tile_height + tile_height / 2.0f
            );
        }

        private class Node {
            public int index;
            public float f;

            public Node(int index, float f) {
                this.index = index;
                this.f = f;
            }
        }

        public MapPath? find_path(MapCoord start, MapCoord destination) {
            if (!in_bounds(start) || is_solid_tile(destination)) {
                return null;
            }

            int count = width * height;
            var g_scores = new float[count];
            var parents = new int[count];
            var closed = new bool[count];
            for (int i = 0; i < count; i++) {
                g_scores[i] = float.MAX;
                parents[i] = -1;
            }

            int start_index = start.y * width + start.x;
            int dest_index = destination.y * width + destination.x;

            var open = new Gee.PriorityQueue<Node>((a, b) => {
                return a.f < b.f ? -1 : (a.f > b.f ? 1 : 0);
            });

            g_scores[start_index] = 0;
            open.offer(new Node(start_index, heuristic(start, destination)));

            MapCoord[] directions = MapCoord.directions();

            while (!open.is_empty) {
                Node current = open.poll();
                int ci = current.index;

                if (ci == dest_index) {
                    return reconstruct_path(parents, ci);
                }
                if (closed[ci]) {
                    continue;
                }
                closed[ci] = true;

                var coord = MapCoord(ci % width, ci / width);
                foreach (var dir in directions) {
                    var next = MapCoord(coord.x + dir.x, coord.y + dir.y);
                    if (is_solid_tile(next)) {
                        continue;
                    }

                    int ni = next.y * width + next.x;
                    if (closed[ni]) {
                        continue;
                    }

                    float tentative = g_scores[ci] + 1;
                    if (tentative < g_scores[ni]) {
                        g_scores[ni] = tentative;
                        parents[ni] = ci;
                        open.offer(new Node(ni, tentative + heuristic(next, destination)));
                    }
                }
            }

            return null;
        }

        private static float heuristic(MapCoord a, MapCoord b) {
            return (float) ((a.x - b.x).abs() + (a.y - b.y).abs());
        }

        private MapPath reconstruct_path(int[] parents, int index) {
            var reversed = new Gee.ArrayList<MapCoord?>();
            int current = index;
            while (current != -1) {
                reversed.add(MapCoord(current % width, current / width));
                current = parents[current];
            }

            var coords = new MapCoord[reversed.size];
            for (int i = 0; i < reversed.size; i++) {
                coords[i] = (!) reversed[reversed.size - 1 - i];
            }
            return new MapPath(coords);
        }

        private Gee.ArrayList<MapObject> load_objects() {
            var result = new Gee.ArrayList<MapObject>();
            collect_objects(tmx.ly_head, result);
            return result;
        }

        private void collect_objects(Tmx.Layer? head_layer, Gee.ArrayList<MapObject> result) {
            unowned Tmx.Layer? layer = head_layer;

            while (layer != null) {
                unowned var l = (!) layer;

                if (l.type == Tmx.LayerType.GROUP) {
                    collect_objects(l.content_group_head, result);
                } else if (l.type == Tmx.LayerType.OBJGR && l.content_objgr != null) {
                    unowned Tmx.Object? obj = ((!) l.content_objgr).head;
                    while (obj != null) {
                        unowned var o = (!) obj;
                        MapObject? parsed = parse_object(o);
                        if (parsed != null) {
                            result.add((!) parsed);
                        }
                        obj = o.next;
                    }
                }

                layer = l.next;
            }
        }

        private MapObject? parse_object(Tmx.Object o) {
            // Type comes from Tiled's class/type field, or from a custom `type` property
            string? type = o.type;
            if (type == null || ((!) type).length == 0) {
                type = prop_string(o.properties, "type");
            }
            if (type == null) {
                return null;
            }

            ObjectKind? kind = ObjectKind.from_string((!) type);
            if (kind == null) {
                Debug.warn("Map `%s`: unknown object type `%s`".printf(name, (!) type));
                return null;
            }

            string obj_name = o.name != null ? (!) o.name : "";
            if (obj_name.length == 0 && kind != ObjectKind.SPAWN) {
                Debug.warn("Map `%s`: object #%u of type `%s` has no name".printf(name, o.id, (!) type));
                return null;
            }
            if (obj_name.length == 0) {
                obj_name = "default";
            }

            var rect = Rect((float) o.x, (float) o.y, (float) o.width, (float) o.height);
            if (o.obj_type == Tmx.ObjType.TILE) {
                // Tile objects are anchored at their bottom-left corner
                rect.y -= rect.h;
            }

            var mo = new MapObject((!) kind, obj_name, rect);
            mo.script = prop_string(o.properties, "script");
            mo.sprite = prop_string(o.properties, "sprite");
            mo.facing = prop_string(o.properties, "facing");
            mo.display_name = prop_string(o.properties, "display_name");
            mo.once = prop_string(o.properties, "once") == "true";
            return mo;
        }

        private static string? prop_string(Tmx.Properties? props, string key) {
            if (props == null) {
                return null;
            }
            unowned Tmx.Property? p = Tmx.get_property((!) props, key);
            if (p == null) {
                return null;
            }

            unowned var prop = (!) p;
            switch (prop.type) {
                case Tmx.PropertyType.STRING:
                    return prop.value.string;
                case Tmx.PropertyType.FILE:
                    return prop.value.file;
                case Tmx.PropertyType.BOOL:
                    return prop.value.boolean != 0 ? "true" : "false";
                case Tmx.PropertyType.INT:
                    return prop.value.integer.to_string();
                case Tmx.PropertyType.FLOAT:
                    return prop.value.decimal.to_string();
                default:
                    return null;
            }
        }

        public MapObject? find_object(ObjectKind kind, string obj_name) {
            foreach (var o in objects) {
                if (o.kind == kind && o.name == obj_name) {
                    return o;
                }
            }
            return null;
        }

        public Gee.List<MapObject> objects_of(ObjectKind kind) {
            var list = new Gee.ArrayList<MapObject>();
            foreach (var o in objects) {
                if (o.kind == kind) {
                    list.add(o);
                }
            }
            return list;
        }

        public bool has_layer(string layer_name) {
            return tmx.find_layer_by_name(layer_name) != null;
        }

        public void render_layer(Renderer renderer, Camera camera, string layer_name) {
            unowned Tmx.Layer? layer = tmx.find_layer_by_name(layer_name);
            if (layer == null || ((!) layer).type != Tmx.LayerType.LAYER) {
                return;
            }
            unowned var l = (!) layer;
            if (!l.visible) {
                return;
            }

            int x0 = int.max(0, (int) (camera.position.x / tile_width));
            int y0 = int.max(0, (int) (camera.position.y / tile_height));
            int x1 = int.min(width - 1, (int) ((camera.position.x + camera.view_width) / tile_width));
            int y1 = int.min(height - 1, (int) ((camera.position.y + camera.view_height) / tile_height));

            for (int y = y0; y <= y1; y++) {
                for (int x = x0; x <= x1; x++) {
                    uint gid = l.content_gids[y * width + x] & Tmx.FLIP_BITS_REMOVAL;
                    if (gid == 0 || gid >= tmx.tilecount || tmx.tiles[gid] == null) {
                        continue;
                    }

                    var tile = tmx.tiles[gid];
                    unowned Tmx.TileSet tile_set = (!) tile->tileset;
                    SDL.Render.Texture* texture;
                    if (tile->image != null) {
                        texture = ((!) tile->image).resource_image;
                    } else {
                        texture = ((!) tile_set.image).resource_image;
                    }
                    if (texture == null) {
                        continue;
                    }

                    var src = SDL.Rect.FRect() {
                        x = tile->ul_x,
                        y = tile->ul_y,
                        w = tile_set.tile_width,
                        h = tile_set.tile_height
                    };
                    var dst = SDL.Rect.FRect() {
                        x = x * tile_width - camera.position.x,
                        // Tiles taller than the grid are anchored at the bottom
                        y = (y + 1) * tile_height - (float) tile_set.tile_height - camera.position.y,
                        w = tile_set.tile_width,
                        h = tile_set.tile_height
                    };

                    if (l.opacity < 1.0) {
                        SDL.Render.set_texture_alpha_mod(texture, (uint8) (l.opacity * 255));
                    }
                    SDL.Render.render_texture(renderer.sdl, texture, src, dst);
                    if (l.opacity < 1.0) {
                        SDL.Render.set_texture_alpha_mod(texture, 255);
                    }
                }
            }
        }

        public void render_debug(Renderer renderer, Camera camera) {
            for (int y = 0; y < height; y++) {
                for (int x = 0; x < width; x++) {
                    if (solid[y * width + x]) {
                        var r = Rect(x * tile_width, y * tile_height, tile_width, tile_height);
                        renderer.draw_rect(camera.rect_to_view(r), Color(0, 0, 200));
                    }
                }
            }

            foreach (var o in objects) {
                Color c;
                switch (o.kind) {
                    case ObjectKind.TRIGGER: c = Color(255, 200, 0); break;
                    case ObjectKind.INTERACTIVE: c = Color(0, 220, 120); break;
                    case ObjectKind.SPAWN: c = Color(220, 0, 220); break;
                    default: c = Color(0, 200, 255); break;
                }
                Rect r = o.rect.w > 0 ? o.rect : Rect(o.rect.x - 3, o.rect.y - 3, 6, 6);
                renderer.draw_rect(camera.rect_to_view(r), c);
            }
        }
    }

    public struct MapCoord {
        public int x;
        public int y;

        public MapCoord(int x, int y) {
            this.x = x;
            this.y = y;
        }

        public bool equals(MapCoord other) {
            return x == other.x && y == other.y;
        }

        public static MapCoord[] directions() {
            return {
                MapCoord(1, 0),
                MapCoord(0, 1),
                MapCoord(-1, 0),
                MapCoord(0, -1)
            };
        }
    }

    public class MapPath {
        public MapCoord[] coords;

        public MapPath(MapCoord[] coords) {
            this.coords = coords;
        }

        public void render_debug(Renderer renderer, Camera camera, Map map) {
            for (int i = 0; i + 1 < coords.length; i++) {
                var a = camera.to_view(map.tile_center(coords[i]));
                var b = camera.to_view(map.tile_center(coords[i + 1]));
                renderer.set_color(Color(255, 60, 60));
                SDL.Render.render_line(renderer.sdl, a.x, a.y, b.x, b.y);
            }
        }
    }

    public enum ObjectKind {
        NPC,
        TRIGGER,
        INTERACTIVE,
        SPAWN;

        public static ObjectKind? from_string(string s) {
            switch (s.down()) {
                case "npc": return NPC;
                case "trigger": return TRIGGER;
                case "interactive": return INTERACTIVE;
                case "spawn": return SPAWN;
                default: return null;
            }
        }
    }

    public class MapObject {
        public ObjectKind kind;
        public string name;
        public Rect rect;
        public string? script;
        public string? sprite;
        public string? facing;
        public string? display_name;
        public bool once;

        public MapObject(ObjectKind kind, string name, Rect rect) {
            this.kind = kind;
            this.name = name;
            this.rect = rect;
        }

        public Vector2 anchor() {
            return rect.center();
        }

        public string script_name() {
            return script != null ? (!) script : name;
        }
    }
}
