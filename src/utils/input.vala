using SDL.Events;
using SDL.Keyboard;
using SDL.Gamepad;

using Carol.Utils.Math;

namespace Carol.Utils.Input {
    public enum Action {
        NONE,
        UP,
        DOWN,
        LEFT,
        RIGHT,
        CONFIRM,
        CANCEL,
        INVENTORY,
        DEBUG;
    }

    private enum Pad {
        NONE,
        DPAD,
        A,
        B,
        MENU,
        ITEMS
    }

    private const int16 STICK_THRESHOLD = 12000;

    private Gee.HashMap<int, SDL.Gamepad.Gamepad>? gamepads = null;
    private bool pad_up;
    private bool pad_down;
    private bool pad_left;
    private bool pad_right;
    private int16 stick_x;
    private int16 stick_y;

    // Finger id -> touched control, and the d-pad direction of the finger on it
    private Gee.HashMap<uint64?, int>? fingers = null;
    private Vector2 dpad_vector;
    private Action touch_action = Action.NONE;
    private Action stick_action = Action.NONE;

    #if ANDROID
    private bool touch_visible = true;
    #else
    private bool touch_visible = false;
    #endif

    // The map editor uses touches as a pointer instead
    public bool touch_overlay = true;

    private float win_w = 640;
    private float win_h = 480;

    public void init() {
        gamepads = new Gee.HashMap<int, SDL.Gamepad.Gamepad>();
        fingers = new Gee.HashMap<uint64?, int>(
            (k) => (uint) ((!) k ^ ((!) k >> 32)),
            (a, b) => (!) a == (!) b
        );
        if (Environment.get_variable("CAROL_TOUCH") == "1") {
            touch_visible = true;
        }
        #if ANDROID
        SDL.Hints.set_hint(SDL.Hints.ANDROID_TRAP_BACK_BUTTON, "1");
        #endif
    }

    private struct Layout {
        Vector2 dpad;
        float dpad_r;
        Vector2 a;
        Vector2 b;
        float button_r;
        Vector2 menu;
        Vector2 items;
        float small_r;
    }

    // Window pixel layout. On wide screens the controls go into the side bars.
    private Layout layout() {
        Layout l = {};
        float h = win_h;
        float bar = (win_w - h * 4.0f / 3.0f) / 2.0f;

        l.dpad_r = h * 0.15f;
        l.button_r = h * 0.08f;
        l.small_r = h * 0.05f;

        if (bar >= h * 0.32f) {
            l.dpad = Vector2(bar / 2.0f, h * 0.68f);
            float rx = win_w - bar / 2.0f;
            l.a = Vector2(rx + h * 0.06f, h * 0.62f);
            l.b = Vector2(rx - h * 0.08f, h * 0.80f);
            l.menu = Vector2(rx + h * 0.07f, h * 0.12f);
            l.items = Vector2(rx - h * 0.07f, h * 0.12f);
        } else {
            l.dpad = Vector2(h * 0.22f, h * 0.74f);
            l.a = Vector2(win_w - h * 0.11f, h * 0.70f);
            l.b = Vector2(win_w - h * 0.27f, h * 0.84f);
            l.menu = Vector2(win_w - h * 0.07f, h * 0.08f);
            l.items = Vector2(win_w - h * 0.20f, h * 0.08f);
        }
        return l;
    }

    private bool inside(Vector2 p, Vector2 c, float r) {
        float dx = p.x - c.x;
        float dy = p.y - c.y;
        return dx * dx + dy * dy <= r * r;
    }

    private Pad hit(Vector2 p, Layout l) {
        if (inside(p, l.dpad, l.dpad_r * 1.3f)) return Pad.DPAD;
        if (inside(p, l.a, l.button_r * 1.3f)) return Pad.A;
        if (inside(p, l.b, l.button_r * 1.3f)) return Pad.B;
        if (inside(p, l.menu, l.small_r * 1.5f)) return Pad.MENU;
        if (inside(p, l.items, l.small_r * 1.5f)) return Pad.ITEMS;
        return Pad.NONE;
    }

    private Action dpad_direction(Vector2 v) {
        if (v.x * v.x + v.y * v.y < 0.04f) return Action.NONE;
        if (GLib.Math.fabsf(v.x) > GLib.Math.fabsf(v.y)) {
            return v.x < 0 ? Action.LEFT : Action.RIGHT;
        }
        return v.y < 0 ? Action.UP : Action.DOWN;
    }

    private Action pad_action(Pad pad) {
        switch (pad) {
            case Pad.A: return Action.CONFIRM;
            case Pad.B: return Action.CANCEL;
            case Pad.MENU: return Action.CANCEL;
            case Pad.ITEMS: return Action.INVENTORY;
            default: return Action.NONE;
        }
    }

    private void handle_finger(Event e) {
        var l = layout();
        var p = Vector2(e.tfinger.x * win_w, e.tfinger.y * win_h);
        uint64 id = e.tfinger.finger_id;
        var map = (!) fingers;
        if (!touch_overlay) {
            map.clear();
            dpad_vector = Vector2(0, 0);
            return;
        }
        touch_visible = true;

        if (e.type == EventType.FINGER_DOWN) {
            Pad pad = hit(p, l);
            if (pad == Pad.NONE) {
                return;
            }
            map[id] = pad;
            if (pad == Pad.DPAD) {
                dpad_vector = Vector2((p.x - l.dpad.x) / l.dpad_r, (p.y - l.dpad.y) / l.dpad_r);
                touch_action = dpad_direction(dpad_vector);
            } else {
                touch_action = pad_action(pad);
            }
        } else if (e.type == EventType.FINGER_MOTION) {
            if (!map.has_key(id) || map[id] != Pad.DPAD) {
                return;
            }
            Action before = dpad_direction(dpad_vector);
            dpad_vector = Vector2((p.x - l.dpad.x) / l.dpad_r, (p.y - l.dpad.y) / l.dpad_r);
            Action after = dpad_direction(dpad_vector);
            if (after != before) {
                touch_action = after;
            }
        } else {
            if (map.has_key(id) && map[id] == Pad.DPAD) {
                dpad_vector = Vector2(0, 0);
            }
            map.unset(id);
        }
    }

    private Action stick_direction() {
        if (GLib.Math.fabsf(stick_x) < STICK_THRESHOLD && GLib.Math.fabsf(stick_y) < STICK_THRESHOLD) {
            return Action.NONE;
        }
        if (GLib.Math.fabsf(stick_x) > GLib.Math.fabsf(stick_y)) {
            return stick_x < 0 ? Action.LEFT : Action.RIGHT;
        }
        return stick_y < 0 ? Action.UP : Action.DOWN;
    }

    // Must see every event before its coordinates are converted to the logical view.
    public void process(Event e, int window_w, int window_h) {
        win_w = window_w;
        win_h = window_h;
        touch_action = Action.NONE;
        stick_action = Action.NONE;

        switch (e.type) {
            case EventType.GAMEPAD_ADDED:
                SDL.Gamepad.Gamepad? pad = open_gamepad(e.gdevice.which);
                if (pad != null) {
                    ((!) gamepads)[(int) e.gdevice.which] = (!) pad;
                    Debug.info("Gamepad connected");
                }
                break;
            case EventType.GAMEPAD_REMOVED:
                SDL.Gamepad.Gamepad? pad = ((!) gamepads)[(int) e.gdevice.which];
                if (pad != null) {
                    close_gamepad((!) pad);
                    ((!) gamepads).unset((int) e.gdevice.which);
                }
                pad_up = pad_down = pad_left = pad_right = false;
                stick_x = stick_y = 0;
                break;
            case EventType.GAMEPAD_BUTTON_DOWN:
            case EventType.GAMEPAD_BUTTON_UP:
                bool down = e.type == EventType.GAMEPAD_BUTTON_DOWN;
                switch (e.gbutton.button) {
                    case GamepadButton.DPAD_UP: pad_up = down; break;
                    case GamepadButton.DPAD_DOWN: pad_down = down; break;
                    case GamepadButton.DPAD_LEFT: pad_left = down; break;
                    case GamepadButton.DPAD_RIGHT: pad_right = down; break;
                    default: break;
                }
                if (down) touch_visible = false;
                break;
            case EventType.GAMEPAD_AXIS_MOTION:
                Action before = stick_direction();
                if (e.gaxis.axis == GamepadAxis.LEFTX) stick_x = e.gaxis.value;
                if (e.gaxis.axis == GamepadAxis.LEFTY) stick_y = e.gaxis.value;
                Action after = stick_direction();
                if (after != before) stick_action = after;
                break;
            case EventType.FINGER_DOWN:
            case EventType.FINGER_MOTION:
            case EventType.FINGER_UP:
            case EventType.FINGER_CANCELED:
                handle_finger(e);
                break;
            #if !ANDROID
            case EventType.KEY_DOWN:
                touch_visible = false;
                break;
            #endif
            default:
                break;
        }
    }

    private Action gamepad_action(GamepadButton button) {
        switch (button) {
            case GamepadButton.DPAD_UP: return Action.UP;
            case GamepadButton.DPAD_DOWN: return Action.DOWN;
            case GamepadButton.DPAD_LEFT: return Action.LEFT;
            case GamepadButton.DPAD_RIGHT: return Action.RIGHT;
            case GamepadButton.SOUTH: return Action.CONFIRM;
            case GamepadButton.EAST:
            case GamepadButton.START:
                return Action.CANCEL;
            case GamepadButton.NORTH:
            case GamepadButton.BACK:
                return Action.INVENTORY;
            default: return Action.NONE;
        }
    }

    public Action action_of(Event e) {
        switch (e.type) {
            case EventType.KEY_DOWN:
                break;
            case EventType.GAMEPAD_BUTTON_DOWN:
                return gamepad_action(e.gbutton.button);
            case EventType.GAMEPAD_AXIS_MOTION:
                return stick_action;
            case EventType.FINGER_DOWN:
            case EventType.FINGER_MOTION:
                return touch_action;
            default:
                return Action.NONE;
        }

        switch (e.key.scancode) {
            case Scancode.UP:
            case Scancode.W:
                return Action.UP;
            case Scancode.DOWN:
            case Scancode.S:
                return Action.DOWN;
            case Scancode.LEFT:
            case Scancode.A:
                return Action.LEFT;
            case Scancode.RIGHT:
            case Scancode.D:
                return Action.RIGHT;
            case Scancode.RETURN:
            case Scancode.KP_ENTER:
            case Scancode.SPACE:
            case Scancode.Z:
            case Scancode.E:
                if (e.key.repeat) return Action.NONE;
                return Action.CONFIRM;
            case Scancode.ESCAPE:
            case Scancode.X:
            case Scancode.AC_BACK:
                if (e.key.repeat) return Action.NONE;
                return Action.CANCEL;
            case Scancode.TAB:
            case Scancode.I:
                if (e.key.repeat) return Action.NONE;
                return Action.INVENTORY;
            case Scancode.F1:
                if (e.key.repeat) return Action.NONE;
                return Action.DEBUG;
            default:
                return Action.NONE;
        }
    }

    public bool is_held(Scancode code) {
        unowned uint8[] state = get_keyboard_state();
        int index = (int) code;
        return index < state.length && state[index] != 0;
    }

    private bool dpad_held(float x, float y) {
        float len = GLib.Math.sqrtf(dpad_vector.x * dpad_vector.x + dpad_vector.y * dpad_vector.y);
        if (len < 0.2f) return false;
        return (dpad_vector.x * x + dpad_vector.y * y) / len > 0.38f;
    }

    public bool up_held() {
        return is_held(Scancode.UP) || is_held(Scancode.W) || pad_up || stick_y < -STICK_THRESHOLD || dpad_held(0, -1);
    }

    public bool down_held() {
        return is_held(Scancode.DOWN) || is_held(Scancode.S) || pad_down || stick_y > STICK_THRESHOLD || dpad_held(0, 1);
    }

    public bool left_held() {
        return is_held(Scancode.LEFT) || is_held(Scancode.A) || pad_left || stick_x < -STICK_THRESHOLD || dpad_held(-1, 0);
    }

    public bool right_held() {
        return is_held(Scancode.RIGHT) || is_held(Scancode.D) || pad_right || stick_x > STICK_THRESHOLD || dpad_held(1, 0);
    }

    private bool finger_on(Pad pad) {
        foreach (int p in ((!) fingers).values) {
            if (p == pad) return true;
        }
        return false;
    }

    private void circle(SDL.Render.Renderer r, Vector2 c, float radius, Color color) {
        const int SEGMENTS = 32;
        var fc = SDL.Pixels.FColor() { r = color.r / 255.0f, g = color.g / 255.0f, b = color.b / 255.0f, a = color.a / 255.0f };
        var vertices = new SDL.Render.Vertex[SEGMENTS + 1];
        var indices = new int[SEGMENTS * 3];

        vertices[0] = { { c.x, c.y }, fc, { 0, 0 } };
        for (int i = 0; i < SEGMENTS; i++) {
            float a = (float) (2.0 * GLib.Math.PI * i / SEGMENTS);
            vertices[i + 1] = { { c.x + radius * GLib.Math.cosf(a), c.y + radius * GLib.Math.sinf(a) }, fc, { 0, 0 } };
            indices[i * 3] = 0;
            indices[i * 3 + 1] = i + 1;
            indices[i * 3 + 2] = (i + 1) % SEGMENTS + 1;
        }
        SDL.Render.render_geometry(r, null, vertices, indices);
    }

    private void label(Render.Renderer r, Vector2 c, string text, float scale) {
        float w = Render.Renderer.text_width(text, scale);
        r.text(c.x - w / 2.0f, c.y - Render.GLYPH * scale / 2.0f, text, scale, Color(255, 255, 255, 220));
    }

    // Drawn in window pixels, over the letterbox bars when there is room.
    public void render_touch(Render.Renderer r) {
        if (!touch_visible || !touch_overlay) {
            return;
        }

        int w, h;
        SDL.Render.set_render_logical_presentation(r.sdl, 0, 0, SDL.Render.RendererLogicalPresentation.DISABLED);
        SDL.Render.get_render_output_size(r.sdl, out w, out h);
        win_w = w;
        win_h = h;

        var l = layout();
        var base_color = Color(255, 255, 255, 50);
        var pressed = Color(255, 255, 255, 110);
        float text_scale = float.max(2.0f, h / 240.0f);

        circle(r.sdl, l.dpad, l.dpad_r, base_color);
        Action dir = dpad_direction(dpad_vector);
        float arm = l.dpad_r * 0.62f;
        float knob = l.dpad_r * 0.3f;
        circle(r.sdl, Vector2(l.dpad.x, l.dpad.y - arm), knob, dir == Action.UP ? pressed : base_color);
        circle(r.sdl, Vector2(l.dpad.x, l.dpad.y + arm), knob, dir == Action.DOWN ? pressed : base_color);
        circle(r.sdl, Vector2(l.dpad.x - arm, l.dpad.y), knob, dir == Action.LEFT ? pressed : base_color);
        circle(r.sdl, Vector2(l.dpad.x + arm, l.dpad.y), knob, dir == Action.RIGHT ? pressed : base_color);

        circle(r.sdl, l.a, l.button_r, finger_on(Pad.A) ? pressed : base_color);
        circle(r.sdl, l.b, l.button_r, finger_on(Pad.B) ? pressed : base_color);
        circle(r.sdl, l.menu, l.small_r, finger_on(Pad.MENU) ? pressed : base_color);
        circle(r.sdl, l.items, l.small_r, finger_on(Pad.ITEMS) ? pressed : base_color);

        label(r, l.a, "A", text_scale);
        label(r, l.b, "B", text_scale);
        label(r, l.menu, "=", text_scale * 0.8f);
        label(r, l.items, "I", text_scale * 0.8f);

        SDL.Render.set_render_logical_presentation(r.sdl, Render.VIEW_WIDTH, Render.VIEW_HEIGHT,
            SDL.Render.RendererLogicalPresentation.LETTERBOX);
    }
}
