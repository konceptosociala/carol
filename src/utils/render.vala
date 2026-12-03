using Carol.Utils.Math;

namespace Carol.Utils.Render {

    /** Logical resolution of the game. The window is letterboxed to it. */
    public const int VIEW_WIDTH = 640;
    public const int VIEW_HEIGHT = 480;

    /** Size of one glyph of SDL's built-in debug font, in pixels, at scale 1. */
    public const int GLYPH = 8;

    public class Renderer {
        public SDL.Render.Renderer sdl;

        public Renderer(SDL.Render.Renderer sdl) {
            this.sdl = sdl;
            SDL.Render.set_render_draw_blend_mode(sdl, SDL.BlendModes.BlendMode.BLEND);
        }

        public void set_color(Color c) {
            SDL.Render.set_render_draw_color(sdl, c.r, c.g, c.b, c.a);
        }

        public void fill_rect(Rect r, Color c) {
            set_color(c);
            SDL.Render.render_fill_rect(sdl, r.to_sdl());
        }

        public void draw_rect(Rect r, Color c) {
            set_color(c);
            SDL.Render.render_rect(sdl, r.to_sdl());
        }

        public void set_scale(float scale) {
            SDL.Render.set_render_scale(sdl, scale, scale);
        }

        /** Draws text with SDL's debug font. Coordinates are in unscaled view pixels. */
        public void text(float x, float y, string str, float scale = 2.0f, Color color = Color(255, 255, 255)) {
            set_scale(scale);
            set_color(color);
            SDL.Render.render_debug_text(sdl, x / scale, y / scale, str);
            set_scale(1.0f);
        }

        /** Draws text with a 1px dark shadow, for readability over the map. */
        public void text_shadow(float x, float y, string str, float scale = 2.0f, Color color = Color(255, 255, 255)) {
            text(x + scale, y + scale, str, scale, Color(0, 0, 0, color.a));
            text(x, y, str, scale, color);
        }

        public static float text_width(string str, float scale = 2.0f) {
            return str.char_count() * GLYPH * scale;
        }

        /** Draws a panel: translucent dark fill with a light border. */
        public void panel(Rect r, uint8 alpha = 220) {
            fill_rect(r, Color(16, 16, 32, alpha));
            draw_rect(r, Color(230, 230, 230));
            draw_rect(r.expand(-2), Color(90, 90, 120));
        }
    }

    /** Greedy word wrap for fixed-width text. Honours explicit newlines. */
    public string[] wrap_text(string text, int max_chars) {
        var lines = new Gee.ArrayList<string>();

        foreach (string paragraph in text.split("\n")) {
            var line = new StringBuilder();

            foreach (string word in paragraph.split(" ")) {
                if (word.length == 0) {
                    continue;
                }

                int extra = line.len == 0 ? word.char_count() : word.char_count() + 1;
                if (line.str.char_count() + extra > max_chars && line.len > 0) {
                    lines.add(line.str);
                    line.truncate(0);
                }

                // Hard-split words that are longer than a whole line
                string rest = word;
                while (rest.char_count() > max_chars) {
                    lines.add(rest.substring(0, rest.index_of_nth_char(max_chars)));
                    rest = rest.substring(rest.index_of_nth_char(max_chars));
                }

                if (line.len > 0) {
                    line.append_c(' ');
                }
                line.append(rest);
            }

            lines.add(line.str);
        }

        return lines.to_array();
    }
}
