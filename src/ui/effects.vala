using Carol.Utils.Render;
using Carol.Utils.Math;
using Carol.Utils.Input;

namespace Carol.Ui {

    /** Full-screen fades/flashes and the solid background set by scripts. */
    public class Effects {
        /** Solid color drawn over the map (set_bg), or null. */
        public Color? background = null;

        private Color fade_color = Color(0, 0, 0);
        private float alpha = 0;
        private float target = 0;
        private float speed = 1;

        public bool is_busy { get { return alpha != target; } }
        public bool is_opaque { get { return alpha >= 1 && target >= 1; } }

        public void fade_out(Color color, float seconds) {
            fade_color = color;
            target = 1;
            speed = 1 / float.max(seconds, 0.01f);
        }

        public void fade_in(float seconds) {
            target = 0;
            speed = 1 / float.max(seconds, 0.01f);
        }

        public void flash(Color color, float seconds = 0.4f) {
            fade_color = color;
            alpha = 1;
            target = 0;
            speed = 1 / float.max(seconds, 0.01f);
        }

        /** Removes any fade instantly (e.g. when loading a save). */
        public void reset() {
            alpha = 0;
            target = 0;
            background = null;
        }

        public void update(float dt) {
            alpha = approach(alpha, target, speed * dt);
        }

        public void render_background(Renderer renderer) {
            if (background != null) {
                renderer.fill_rect(Rect(0, 0, VIEW_WIDTH, VIEW_HEIGHT), (!) background);
            }
        }

        public void render_fade(Renderer renderer) {
            if (alpha > 0) {
                renderer.fill_rect(
                    Rect(0, 0, VIEW_WIDTH, VIEW_HEIGHT),
                    fade_color.with_alpha((uint8) (alpha * 255))
                );
            }
        }
    }

    /** Short notifications at the top of the screen ("Got: Key"). */
    public class Toast {
        private const float DURATION = 2.2f;

        private Gee.ArrayQueue<string> queue = new Gee.ArrayQueue<string>();
        private string? current = null;
        private float timer = 0;

        public void show(string message) {
            queue.offer(message);
        }

        public void update(float dt) {
            if (current == null) {
                current = queue.poll();
                timer = DURATION;
                return;
            }

            timer -= dt;
            if (timer <= 0) {
                current = null;
            }
        }

        public void render(Renderer renderer) {
            if (current == null) {
                return;
            }

            string msg = (!) current;
            float w = Renderer.text_width(msg) + 28;
            var r = Rect((VIEW_WIDTH - w) / 2, 16, w, 32);
            uint8 alpha = (uint8) (float.min(timer / 0.3f, 1) * 230);

            renderer.fill_rect(r, Color(16, 16, 32, alpha));
            renderer.draw_rect(r, Color(230, 230, 230, alpha));
            renderer.text(r.x + 14, r.y + 8, msg, 2, Color(255, 255, 255, alpha));
        }
    }

    /** A vertical list of options navigated with up/down and confirm. */
    public class MenuList {
        public string[] labels;
        public bool[] enabled;
        public int selected = 0;
        public float scale = 3;

        public MenuList(string[] labels) {
            this.labels = labels;
            this.enabled = new bool[labels.length];
            for (int i = 0; i < labels.length; i++) {
                enabled[i] = true;
            }
        }

        /** Returns the confirmed index, or -1. */
        public int handle(Action action) {
            switch (action) {
                case Action.UP:
                    move(-1);
                    break;
                case Action.DOWN:
                    move(1);
                    break;
                case Action.CONFIRM:
                    if (enabled[selected]) {
                        return selected;
                    }
                    break;
                default:
                    break;
            }
            return -1;
        }

        private void move(int delta) {
            for (int i = 0; i < labels.length; i++) {
                selected = mod(selected + delta, labels.length);
                if (enabled[selected]) {
                    return;
                }
            }
        }

        public float line_height { get { return GLYPH * scale + 12; } }

        public void render(Renderer renderer, float center_x, float top) {
            for (int i = 0; i < labels.length; i++) {
                string text = (i == selected ? "> " : "  ") + labels[i];
                float x = center_x - Renderer.text_width(labels[i], scale) / 2 - Renderer.text_width("> ", scale);
                Color c;
                if (!enabled[i]) {
                    c = Color(100, 100, 100);
                } else if (i == selected) {
                    c = Color(255, 220, 120);
                } else {
                    c = Color(220, 220, 220);
                }
                renderer.text_shadow(x, top + i * line_height, text, scale, c);
            }
        }
    }
}
