namespace Carol.Utils.Math {

    public struct Vector2 {
        public float x;
        public float y;

        public const Vector2 ZERO = { 0.0f, 0.0f };

        public Vector2(float x, float y) {
            this.x = x;
            this.y = y;
        }

        public Vector2 normalize() {
            if (is_zero()) {
                return Vector2.ZERO;
            }

            float len = length();
            return Vector2(x / len, y / len);
        }

        public float length() {
            return GLib.Math.sqrtf(x * x + y * y);
        }

        public float distance(Vector2 other) {
            return sub(other).length();
        }

        public Vector2 scalar(float scalar) {
            return Vector2(x * scalar, y * scalar);
        }

        public Vector2 add(Vector2 other) {
            return Vector2(x + other.x, y + other.y);
        }

        public Vector2 sub(Vector2 other) {
            return Vector2(x - other.x, y - other.y);
        }

        public Vector2 add_sep(float x, float y) {
            return Vector2(this.x + x, this.y + y);
        }

        public bool is_zero() {
            return x == 0.0f && y == 0.0f;
        }
    }

    /** Axis-aligned rectangle, y grows downwards (SDL convention). */
    public struct Rect {
        public float x;
        public float y;
        public float w;
        public float h;

        public Rect(float x, float y, float w, float h) {
            this.x = x;
            this.y = y;
            this.w = w;
            this.h = h;
        }

        public float right { get { return x + w; } }
        public float bottom { get { return y + h; } }

        public Vector2 center() {
            return Vector2(x + w / 2, y + h / 2);
        }

        public Rect offset(float dx, float dy) {
            return Rect(x + dx, y + dy, w, h);
        }

        public Rect expand(float amount) {
            return Rect(x - amount, y - amount, w + amount * 2, h + amount * 2);
        }

        public bool contains(Vector2 p) {
            return p.x >= x && p.x < x + w && p.y >= y && p.y < y + h;
        }

        public bool intersects(Rect o) {
            return x < o.x + o.w && o.x < x + w && y < o.y + o.h && o.y < y + h;
        }

        public SDL.Rect.FRect to_sdl() {
            return SDL.Rect.FRect() { x = x, y = y, w = w, h = h };
        }
    }

    public int mod(int a, int n) {
        return (a % n + n) % n;
    }

    public float approach(float value, float target, float step) {
        if (value < target) {
            return float.min(value + step, target);
        }
        return float.max(value - step, target);
    }

    public struct Color {
        public uint8 r;
        public uint8 g;
        public uint8 b;
        public uint8 a;

        public Color(uint8 r, uint8 g, uint8 b, uint8 a = 255) {
            this.r = r;
            this.g = g;
            this.b = b;
            this.a = a;
        }

        public Color with_alpha(uint8 a) {
            return Color(r, g, b, a);
        }

        public static Color? from_name(string name) {
            switch (name.down()) {
                case "black":
                    return Color(0, 0, 0);
                case "white":
                    return Color(255, 255, 255);
                case "red":
                    return Color(200, 30, 30);
                default:
                    return null;
            }
        }

        public SDL.Pixels.Color to_sdl_color() {
            return SDL.Pixels.Color() { r = r, g = g, b = b, a = a };
        }
    }
}
