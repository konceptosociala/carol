using Carol.Utils.Render;
using Carol.Utils.Math;
using Carol.Utils.Input;
using Carol.Gameplay;

namespace Carol.Ui {

    /** Inventory overlay: item list on the left, description on the right. */
    public class InventoryView {
        public bool is_open { get; private set; default = false; }
        private int selected = 0;

        public void open() {
            is_open = true;
            selected = 0;
        }

        public void close() {
            is_open = false;
        }

        public void handle(Action action, Inventory inventory) {
            int n = inventory.stacks.size;
            switch (action) {
                case Action.UP:
                    if (n > 0) selected = mod(selected - 1, n);
                    break;
                case Action.DOWN:
                    if (n > 0) selected = mod(selected + 1, n);
                    break;
                case Action.CANCEL:
                case Action.INVENTORY:
                    close();
                    break;
                default:
                    break;
            }
        }

        public void render(Renderer renderer, Inventory inventory, int health) {
            if (!is_open) {
                return;
            }

            var box = Rect(32, 32, VIEW_WIDTH - 64, VIEW_HEIGHT - 64);
            renderer.panel(box, 240);

            renderer.text(box.x + 16, box.y + 16, "INVENTORY", 3, Color(255, 220, 120));
            string hp = "HP %d/%d".printf(health, Carol.Characters.Player.MAX_HEALTH);
            renderer.text(box.right - 16 - Renderer.text_width(hp), box.y + 20, hp, 2, Color(255, 120, 120));

            var stacks = inventory.stacks;
            if (stacks.size == 0) {
                renderer.text(box.x + 16, box.y + 64, "(empty)", 2, Color(150, 150, 150));
                return;
            }
            selected = selected.clamp(0, stacks.size - 1);

            // Item list
            float list_w = 240;
            float y = box.y + 64;
            for (int i = 0; i < stacks.size; i++) {
                var s = stacks[i];
                string label = s.count > 1 ? "%s x%d".printf(s.item.name, s.count) : s.item.name;
                bool active = i == selected;
                renderer.text(
                    box.x + 16, y,
                    (active ? "> " : "  ") + label,
                    2,
                    active ? Color(255, 220, 120) : Color(220, 220, 220)
                );
                y += 22;
            }

            // Description of the selected item
            float desc_x = box.x + 16 + list_w + 16;
            renderer.set_color(Color(90, 90, 120));
            SDL.Render.render_line(renderer.sdl, desc_x - 8, box.y + 60, desc_x - 8, box.bottom - 16);

            int max_chars = (int) ((box.right - 16 - desc_x) / (GLYPH * 2));
            y = box.y + 64;
            foreach (string line in wrap_text(stacks[selected].item.description, max_chars)) {
                renderer.text(desc_x, y, line, 2, Color(200, 200, 200));
                y += 20;
            }

            renderer.text(box.x + 16, box.bottom - 28, "Tab/Esc: close", 2, Color(120, 120, 140));
        }
    }
}
