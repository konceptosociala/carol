using SDL.Events;

using Carol.Utils;
using Carol.Utils.Render;
using Carol.Utils.Math;
using Carol.Utils.Assets;
using Carol.Utils.Input;
using Carol.Gameplay;
using Carol.Ui;

namespace Carol.Screens {

    public class MainMenuScreen : Screen {
        private const int NEW_GAME = 0;
        private const int CONTINUE = 1;
        private const int EXIT = 2;

        private CarolGame game;
        private Renderer renderer;
        private MenuList menu;
        private Texture? logo = null;
        private string? save_info = null;

        public MainMenuScreen(CarolGame game) {
            this.game = game;
            this.renderer = game.renderer;
            menu = new MenuList({ "New game", "Continue", "Exit" });
        }

        public override void init() {
            try {
                logo = new Texture(renderer, "ui/fatum.png", TextureFilter.LINEAR);
            } catch (AssetError e) {
                Debug.error(e.message);
            }

            menu.enabled[CONTINUE] = SaveGame.exists();
            save_info = SaveGame.describe();
            menu.selected = menu.enabled[CONTINUE] ? CONTINUE : NEW_GAME;
        }

        public override void on_event(Event e) {
            switch (menu.handle(action_of(e))) {
                case NEW_GAME:
                    game.set_screen(new GameScreen(game, false));
                    break;
                case CONTINUE:
                    game.set_screen(new GameScreen(game, true));
                    break;
                case EXIT:
                    game.quit();
                    break;
                default:
                    break;
            }
        }

        public override void render(float dt) {
            if (logo != null) {
                var l = (!) logo;
                float scale = 180.0f / l.height;
                try {
                    l.render(
                        renderer,
                        Vector2((VIEW_WIDTH - l.width * scale) / 2, 24),
                        scale,
                        null
                    );
                } catch (AssetError e) {}
            }

            string title = "C A R O L";
            renderer.text_shadow((VIEW_WIDTH - Renderer.text_width(title, 5)) / 2, 222, title, 5);

            menu.render(renderer, VIEW_WIDTH / 2, 300);

            if (save_info != null && menu.selected == CONTINUE) {
                string info = (!) save_info;
                renderer.text((VIEW_WIDTH - Renderer.text_width(info, 1.5f)) / 2, 300 + menu.line_height * 3 + 8, info, 1.5f, Color(150, 150, 170));
            }

            #if DEBUG
            // CAROL_MENU_SHOT=<file.png>: screenshot of the menu, then quit (layout checks)
            string? shot_path = Environment.get_variable("CAROL_MENU_SHOT");
            if (shot_path != null) {
                SDL.Surface.Surface? shot = SDL.Render.render_read_pixels(renderer.sdl, null);
                if (shot != null) {
                    SDL.Surface.save_png((!) shot, (!) shot_path);
                    SDL.Surface.destroy_surface((!) shot);
                }
                game.quit();
            }
            #endif
        }
    }
}
