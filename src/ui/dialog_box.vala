using Carol.Utils.Render;
using Carol.Utils.Math;
using Carol.Utils.Input;

namespace Carol.Ui {

    /**
     * Message window at the bottom of the screen: typewriter text,
     * optional speaker name, several pages, and an optional choice list.
     */
    public class DialogBox {
        private const float CHARS_PER_SECOND = 50f;
        private const float TEXT_SCALE = 2f;
        private const float LINE_HEIGHT = 20f;
        private const float PADDING = 14f;
        private const float BOX_X = 16f;
        private const float BOX_WIDTH = VIEW_WIDTH - 32f;
        private const int MAX_LINES = 4;

        public bool is_open { get; private set; default = false; }
        /** 1-based index of the last chosen option, 0 if none. */
        public int choice_result { get; private set; default = 0; }

        private string? speaker = null;
        private Gee.ArrayList<Gee.List<string>> pages = new Gee.ArrayList<Gee.List<string>>();
        private int page = 0;
        private float revealed = 0;
        private float time = 0;

        private string[] choices = {};
        private int selected = 0;

        // Last shown page, reused by a choice without a prompt
        private Gee.List<string>? last_page = null;
        private string? last_speaker = null;

        private static int max_chars() {
            return (int) ((BOX_WIDTH - PADDING * 2) / (GLYPH * TEXT_SCALE));
        }

        public void show(string? speaker, string[] texts) {
            this.speaker = speaker;
            this.choices = {};
            pages.clear();

            foreach (string text in texts) {
                string[] lines = wrap_text(text, max_chars());
                for (int i = 0; i < lines.length; i += MAX_LINES) {
                    var chunk = new Gee.ArrayList<string>();
                    for (int j = i; j < int.min(i + MAX_LINES, lines.length); j++) {
                        chunk.add(lines[j]);
                    }
                    pages.add(chunk);
                }
            }

            if (pages.size == 0) {
                pages.add(new Gee.ArrayList<string>());
            }

            open_page(0);
            is_open = true;
        }

        /**
         * Shows a list of options. Without a prompt, the options appear
         * under the last shown message (with its speaker).
         */
        public void show_choice(string? speaker, string? prompt, string[] options) {
            if (prompt != null) {
                show(speaker, { (!) prompt });
                // Only the last page carries the options
            } else {
                this.speaker = last_speaker;
                pages.clear();
                pages.add(last_page ?? new Gee.ArrayList<string>());
                open_page(0);
                revealed = float.MAX;
                is_open = true;
            }

            choices = options;
            selected = 0;
            choice_result = 0;
        }

        private void open_page(int index) {
            page = index;
            revealed = 0;
            last_page = pages[index];
            last_speaker = speaker;
        }

        private int page_length() {
            int total = 0;
            foreach (string line in pages[page]) {
                total += line.char_count();
            }
            return total;
        }

        private bool page_complete() {
            return revealed >= page_length();
        }

        private bool on_last_page() {
            return page == pages.size - 1;
        }

        private bool choices_visible() {
            return choices.length > 0 && on_last_page() && page_complete();
        }

        public void update(float dt) {
            time += dt;
            if (is_open && !page_complete()) {
                revealed += CHARS_PER_SECOND * dt;
            }
        }

        public void handle(Action action) {
            if (!is_open) {
                return;
            }

            switch (action) {
                case Action.UP:
                    if (choices_visible()) {
                        selected = mod(selected - 1, choices.length);
                    }
                    break;

                case Action.DOWN:
                    if (choices_visible()) {
                        selected = mod(selected + 1, choices.length);
                    }
                    break;

                case Action.CONFIRM:
                    if (!page_complete()) {
                        revealed = float.MAX;
                    } else if (!on_last_page()) {
                        open_page(page + 1);
                    } else if (choices.length > 0) {
                        choice_result = selected + 1;
                        close();
                    } else {
                        close();
                    }
                    break;

                default:
                    break;
            }
        }

        public void close() {
            is_open = false;
            choices = {};
        }

        public void render(Renderer renderer) {
            if (!is_open) {
                return;
            }

            var lines = pages[page];
            int option_lines = choices_visible() ? choices.length : 0;
            int text_lines = int.max(lines.size, 1);
            float height = PADDING * 2 + (text_lines + option_lines) * LINE_HEIGHT - 4;
            height = float.max(height, PADDING * 2 + 3 * LINE_HEIGHT);

            var box = Rect(BOX_X, VIEW_HEIGHT - 16 - height, BOX_WIDTH, height);

            if (speaker != null) {
                string name = (!) speaker;
                float w = Renderer.text_width(name) + PADDING * 2;
                var tab = Rect(box.x, box.y - 28, w, 30);
                renderer.panel(tab, 235);
                renderer.text(tab.x + PADDING, tab.y + 8, name, TEXT_SCALE, Color(255, 220, 120));
            }

            renderer.panel(box, 235);

            // Typewriter: draw only the revealed characters
            int budget = (int) float.min(revealed, (float) int.MAX);
            float y = box.y + PADDING;
            foreach (string line in lines) {
                int n = line.char_count();
                string shown = n <= budget ? line : line.substring(0, line.index_of_nth_char(int.max(budget, 0)));
                renderer.text(box.x + PADDING, y, shown, TEXT_SCALE);
                budget -= n;
                y += LINE_HEIGHT;
                if (budget <= 0) {
                    break;
                }
            }

            if (choices_visible()) {
                y = box.y + PADDING + text_lines * LINE_HEIGHT;
                for (int i = 0; i < choices.length; i++) {
                    bool active = i == selected;
                    Color c = active ? Color(255, 220, 120) : Color(190, 190, 190);
                    renderer.text(box.x + PADDING, y, (active ? "> " : "  ") + choices[i], TEXT_SCALE, c);
                    y += LINE_HEIGHT;
                }
            } else if (page_complete() && ((int) (time * 2)) % 2 == 0) {
                // Blinking "continue" marker
                renderer.text(box.right - PADDING - 16, box.bottom - PADDING - 12, "v", TEXT_SCALE, Color(255, 220, 120));
            }
        }
    }
}
