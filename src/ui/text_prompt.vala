using SDL.Events;
using SDL.Keyboard;

using Carol.Utils.Render;
using Carol.Utils.Math;

namespace Carol.Ui {
    public enum PromptResult {
        NONE,
        OK,
        CANCEL
    }

    // A one-line text field with OK / Cancel buttons. Opens the on-screen
    // keyboard on phones.
    public class TextPrompt {
        private const float SCALE = 2;

        public bool is_open { get; private set; default = false; }
        public string title = "";
        public string text = "";

        private unowned SDL.Video.Window? window = null;
        private Rect box = Rect(70, 150, 500, 150);

        private Rect ok_rect { get { return Rect(box.x + box.w - 220, box.bottom - 46, 100, 34); } }
        private Rect cancel_rect { get { return Rect(box.x + box.w - 110, box.bottom - 46, 100, 34); } }

        public void open(SDL.Video.Window window, string title, string initial = "") {
            this.window = window;
            this.title = title;
            this.text = initial;
            is_open = true;
            start_text_input(window);
        }

        public void close() {
            if (is_open && window != null) {
                stop_text_input((!) window);
            }
            is_open = false;
        }

        public PromptResult handle(Event e) {
            if (!is_open) {
                return PromptResult.NONE;
            }

            switch (e.type) {
                case EventType.TEXT_INPUT:
                    text += e.text.text;
                    break;
                case EventType.KEY_DOWN:
                    switch (e.key.scancode) {
                        case Scancode.BACKSPACE:
                            if (text.length > 0) {
                                text = text.substring(0, text.index_of_nth_char(text.char_count() - 1));
                            }
                            break;
                        case Scancode.RETURN:
                        case Scancode.KP_ENTER:
                            return finish(PromptResult.OK);
                        case Scancode.ESCAPE:
                        case Scancode.AC_BACK:
                            return finish(PromptResult.CANCEL);
                        default:
                            break;
                    }
                    break;
                case EventType.MOUSE_BUTTON_DOWN:
                    var p = Vector2(e.button.x, e.button.y);
                    if (ok_rect.contains(p)) {
                        return finish(PromptResult.OK);
                    }
                    if (cancel_rect.contains(p)) {
                        return finish(PromptResult.CANCEL);
                    }
                    break;
                default:
                    break;
            }
            return PromptResult.NONE;
        }

        private PromptResult finish(PromptResult result) {
            close();
            return result;
        }

        public void render(Renderer renderer) {
            if (!is_open) {
                return;
            }
            renderer.fill_rect(Rect(0, 0, VIEW_WIDTH, VIEW_HEIGHT), Color(0, 0, 0, 150));
            renderer.panel(box, 245);
            renderer.text(box.x + 14, box.y + 14, title, SCALE, Color(255, 220, 120));

            var field = Rect(box.x + 14, box.y + 46, box.w - 28, 30);
            renderer.fill_rect(field, Color(0, 0, 0, 200));
            renderer.draw_rect(field, Color(150, 150, 170));
            // Show the end of long text
            int max_chars = (int) ((field.w - 16) / (GLYPH * SCALE)) - 1;
            string shown = text.char_count() > max_chars ? text.substring(text.index_of_nth_char(text.char_count() - max_chars)) : text;
            bool caret = (SDL.Timer.get_ticks() / 500) % 2 == 0;
            renderer.text(field.x + 8, field.y + 7, shown + (caret ? "_" : ""), SCALE);

            button(renderer, ok_rect, "OK");
            button(renderer, cancel_rect, "Cancel");
        }

        private void button(Renderer renderer, Rect r, string label) {
            renderer.fill_rect(r, Color(60, 60, 90));
            renderer.draw_rect(r, Color(200, 200, 220));
            renderer.text(r.x + (r.w - Renderer.text_width(label, 1.5f)) / 2, r.y + 11, label, 1.5f);
        }
    }
}
