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
        private const int RUN_TEST = 3;

        private CarolGame game;
        private Renderer renderer;
        private MenuList menu;
        private Texture? logo = null;
        private string? save_info = null;
        private MenuList? tests = null;
        private string[] test_files = {};
        private string? tests_note = null;

        public MainMenuScreen(CarolGame game) {
            this.game = game;
            this.renderer = game.renderer;
            string[] items = { "New game", "Continue", "Exit" };
            #if DEBUG
            items += "Run test";
            #endif
            menu = new MenuList(items);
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

        // Tests come from tests/*.lua of the override folder (or assets)
        private void open_tests() {
            test_files = Vfs.list("tests", ".lua");
            if (test_files.length == 0) {
                tests_note = "No tests in %s/tests".printf(Vfs.override_root() ?? "?");
                return;
            }
            string[] labels = {};
            foreach (string f in test_files) {
                labels += f.substring(0, f.length - 4);
            }
            var list = new MenuList(labels);
            list.scale = 2;
            tests = list;
        }

        private void handle_tests(Action action) {
            var list = (!) tests;
            if (action == Action.CANCEL) {
                tests = null;
                return;
            }
            int chosen = list.handle(action);
            if (chosen >= 0) {
                string? path = Vfs.resolve("tests/" + test_files[chosen]);
                if (path != null) {
                    game.set_screen(new GameScreen(game, false, path));
                }
            }
        }

        public override void on_event(Event e) {
            Action action = action_of(e);
            if (tests != null) {
                handle_tests(action);
                return;
            }
            if (action != Action.NONE) {
                tests_note = null;
            }

            switch (menu.handle(action)) {
                case NEW_GAME:
                    game.set_screen(new GameScreen(game, false));
                    break;
                case CONTINUE:
                    game.set_screen(new GameScreen(game, true));
                    break;
                case EXIT:
                    game.quit();
                    break;
                case RUN_TEST:
                    open_tests();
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

            if (tests != null) {
                renderer.fill_rect(Rect(0, 0, VIEW_WIDTH, VIEW_HEIGHT), Color(0, 0, 0, 200));
                string header = "Run test";
                renderer.text_shadow((VIEW_WIDTH - Renderer.text_width(header, 3)) / 2, 40, header, 3);
                ((!) tests).render(renderer, VIEW_WIDTH / 2, 100);
                return;
            }

            menu.render(renderer, VIEW_WIDTH / 2, 300);

            if (tests_note != null) {
                string note = (!) tests_note;
                renderer.text((VIEW_WIDTH - Renderer.text_width(note, 1.5f)) / 2, VIEW_HEIGHT - 30, note, 1.5f, Color(255, 200, 120));
            }

            if (save_info != null && menu.selected == CONTINUE) {
                string info = (!) save_info;
                renderer.text((VIEW_WIDTH - Renderer.text_width(info, 1.5f)) / 2, 300 + menu.line_height * menu.labels.length + 8, info, 1.5f, Color(150, 150, 170));
            }

            #if DEBUG
            // CAROL_MENU_SHOT=<file.png>: screenshot the menu and quit
            string? shot_path = Environment.get_variable("CAROL_MENU_SHOT");
            if (shot_path != null) {
                game.screenshot_path = shot_path;
                game.quit();
            }
            #endif
        }
    }
}
