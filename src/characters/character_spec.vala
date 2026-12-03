using Carol.Utils;
using Carol.Utils.Math;
using Carol.Utils.Assets;

namespace Carol.Characters {
    public struct AnimSpec {
        public int row;
        public int start;
        public int frames;
        public float fps;
        public bool reversed;

        public AnimSpec(int row, int frames, float fps, bool reversed = false) {
            this.row = row;
            this.start = 0;
            this.frames = frames;
            this.fps = fps;
            this.reversed = reversed;
        }

        public TileCoord[] tiles() {
            var coords = new TileCoord[frames];
            for (int i = 0; i < frames; i++) {
                coords[i] = TileCoord(start + i, row);
            }
            return coords;
        }
    }

    // How a character looks and moves. Defaults follow the LPC sprite sheet
    // layout; anim/<name>.lua next to anim/<name>.png can change any of it.
    public class CharacterSpec {
        public const string DEFAULT_SPRITE = "anim/carol.png";

        public string sprite;
        public string? display_name = null;
        public int frame_width = 64;
        public int frame_height = 64;
        public float speed = 72f;
        public Rect hitbox = Rect(18, 44, 28, 16);
        public AnimSpec walk_up = AnimSpec(8, 9, 10);
        public AnimSpec walk_left = AnimSpec(9, 9, 10);
        public AnimSpec walk_down = AnimSpec(10, 9, 10);
        public AnimSpec walk_right = AnimSpec(11, 9, 10);
        public AnimSpec fall = AnimSpec(20, 6, 8);
        public AnimSpec getup = AnimSpec(20, 6, 8, true);

        private CharacterSpec(string sprite) {
            this.sprite = sprite;
        }

        // Sprite for an id: the explicit one, else anim/<id>.png, else
        // anim/<id without _N suffix>.png (guard_2 -> guard), else the default.
        public static CharacterSpec resolve(string id, string? sprite = null) {
            string path = sprite ?? find_sprite(id) ?? DEFAULT_SPRITE;
            if (sprite == null && find_sprite(id) == null) {
                Debug.warn("No sprite anim/%s.png, using %s".printf(id, DEFAULT_SPRITE));
            }

            var spec = new CharacterSpec(path);
            string config = (path.has_suffix(".png") ? path.substring(0, path.length - 4) : path) + ".lua";
            if (Vfs.exists(config)) {
                spec.load_config(config);
            }
            return spec;
        }

        private static string? find_sprite(string id) {
            string direct = "anim/%s.png".printf(id);
            if (Vfs.exists(direct)) {
                return direct;
            }
            try {
                var suffix = new Regex("_[0-9]+$");
                string base_name = suffix.replace(id, -1, 0, "");
                string by_base = "anim/%s.png".printf(base_name);
                if (base_name != id && Vfs.exists(by_base)) {
                    return by_base;
                }
            } catch (RegexError e) {
                assert_not_reached();
            }
            return null;
        }

        private void load_config(string path) {
            uint8[]? code = Vfs.read(path);
            if (code == null) {
                return;
            }

            var L = new Lua.State();
            L.requiref("_G", Lua.open_base, true);
            L.requiref("math", Lua.open_math, true);
            L.requiref("string", Lua.open_string, true);
            L.set_top(0);

            if (L.load_bufferx((!) code, "@" + path, "t") != Lua.Status.OK
                || L.pcall(0, 1, 0) != Lua.Status.OK) {
                Debug.error("%s: %s".printf(path, L.to_string(-1) ?? "error"));
                return;
            }
            if (L.type(-1) != Lua.Type.TABLE) {
                Debug.error(path + ": must return a table");
                return;
            }

            int t = L.get_top();
            string? name = get_string(L, t, "name");
            if (name != null) display_name = name;

            if (L.get_field(t, "frame") == Lua.Type.TABLE) {
                int f = L.get_top();
                frame_width = (int) get_number(L, f, "w", frame_width);
                frame_height = (int) get_number(L, f, "h", frame_height);
            } else if (L.type(-1) == Lua.Type.NUMBER) {
                frame_width = frame_height = (int) L.to_number(-1);
            }
            L.set_top(t);

            speed = (float) get_number(L, t, "speed", speed);

            if (L.get_field(t, "hitbox") == Lua.Type.TABLE) {
                int h = L.get_top();
                hitbox = Rect(
                    (float) get_number(L, h, "x", hitbox.x),
                    (float) get_number(L, h, "y", hitbox.y),
                    (float) get_number(L, h, "w", hitbox.w),
                    (float) get_number(L, h, "h", hitbox.h)
                );
            }
            L.set_top(t);

            if (L.get_field(t, "animations") == Lua.Type.TABLE) {
                int a = L.get_top();
                walk_up = get_anim(L, a, "walk_up", walk_up);
                walk_left = get_anim(L, a, "walk_left", walk_left);
                walk_down = get_anim(L, a, "walk_down", walk_down);
                walk_right = get_anim(L, a, "walk_right", walk_right);
                fall = get_anim(L, a, "fall", fall);
                // Getting up plays the fall backwards unless given explicitly
                getup = AnimSpec(fall.row, fall.frames, fall.fps, true);
                getup.start = fall.start;
                getup = get_anim(L, a, "getup", getup);
            }
            L.set_top(t);
        }

        private static string? get_string(Lua.State L, int t, string key) {
            string? result = null;
            if (L.get_field(t, key) == Lua.Type.STRING) {
                result = L.to_string(-1);
            }
            L.pop(1);
            return result;
        }

        private static double get_number(Lua.State L, int t, string key, double def) {
            double result = def;
            if (L.get_field(t, key) == Lua.Type.NUMBER) {
                result = L.to_number(-1);
            }
            L.pop(1);
            return result;
        }

        private static AnimSpec get_anim(Lua.State L, int t, string key, AnimSpec def) {
            AnimSpec result = def;
            if (L.get_field(t, key) == Lua.Type.TABLE) {
                int a = L.get_top();
                bool explicit_row = L.get_field(a, "row") == Lua.Type.NUMBER;
                L.pop(1);
                result.row = (int) get_number(L, a, "row", def.row);
                result.start = (int) get_number(L, a, "start", explicit_row ? 0 : def.start);
                result.frames = int.max(1, (int) get_number(L, a, "frames", def.frames));
                result.fps = (float) get_number(L, a, "fps", def.fps);
                if (L.get_field(a, "reversed") == Lua.Type.BOOLEAN) {
                    result.reversed = L.to_boolean(-1);
                } else if (explicit_row) {
                    result.reversed = false;
                }
                L.pop(1);
            }
            L.pop(1);
            return result;
        }
    }
}
