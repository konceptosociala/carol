using SDL.Events;

using Carol.Utils;
using Carol.Utils.Render;
using Carol.Utils.Math;
using Carol.Utils.Assets;
using Carol.Utils.Input;
using Carol.Characters;
using Carol.Gameplay;
using Carol.Maps;
using Carol.Ui;

namespace Carol.Screens {
    public class GameScreen : Screen {
        private const int PAUSE_RESUME = 0;
        private const int PAUSE_SAVE = 1;
        private const int PAUSE_LOAD = 2;
        private const int PAUSE_MENU = 3;
        private const int PAUSE_RELOAD = 4;
        private const float NOTICE_TIME = 8.0f;

        private CarolGame game;
        private Renderer renderer;
        private bool from_save;

        private World? world = null;
        private InventoryView inventory_view = new InventoryView();
        private MenuList? pause = null;

        // Test script to run: a file path, from CAROL_TEST or the debug menu
        private string? test_path = null;
        private bool test_from_menu = false;

        private string? notice = null;
        private Color notice_color = Color(255, 255, 255);
        private float notice_timer = 0;

        public GameScreen(CarolGame game, bool from_save, string? test_path = null) {
            this.game = game;
            this.renderer = game.renderer;
            this.from_save = from_save;
            #if DEBUG
            this.test_from_menu = test_path != null;
            this.test_path = test_path ?? Environment.get_variable("CAROL_TEST");
            #endif
        }

        private void show_notice(string text, Color color) {
            notice = text;
            notice_color = color;
            notice_timer = NOTICE_TIME;
        }

        public override void init() {
            try {
                var w = new World(renderer);
                world = w;

                if (from_save) {
                    SaveGame.load(w);
                } else {
                    w.load_map(START_MAP);
                }

                #if DEBUG
                start_test(w);
                #endif
            } catch (Error e) {
                Debug.error("Cannot start the game: " + e.message);
                world = null;
            }
        }

        #if DEBUG
        private void start_test(World w) {
            if (test_path == null) {
                return;
            }
            var task = w.scripts.run_file((!) test_path, "test");
            if (task == null) {
                Debug.error("Cannot start test " + (!) test_path);
                if (!test_from_menu) {
                    game.quit();
                }
                return;
            }
            ((!) task).blocking = false;
        }
        #endif

        public override void update(float dt) {
            if (world == null) {
                #if DEBUG
                if (test_path != null && !test_from_menu) {
                    game.quit();
                }
                #endif
                return;
            }
            var w = (!) world;

            if (w.quit_requested) {
                if (!test_from_menu) {
                    game.quit();
                    return;
                }
                // A test started from the menu leaves the game open with its result
                w.quit_requested = false;
                string result = w.scripts.last_print ?? "Test finished";
                show_notice(result, result.has_prefix("TEST PASSED") ? Color(120, 255, 120) : Color(255, 200, 120));
            }

            #if DEBUG
            if (w.scripts.last_error != null) {
                show_notice((!) w.scripts.last_error, Color(255, 110, 110));
                w.scripts.last_error = null;
            }
            #endif
            if (notice_timer > 0) {
                notice_timer -= dt;
            }

            if (pause != null || inventory_view.is_open) {
                #if DEBUG
                // Keep test scripts going so they can close the menu again
                if (test_path != null) {
                    w.scripts.update(dt);
                }
                #endif
                return;
            }

            w.update(dt);
        }

        public override void on_event(Event e) {
            if (world == null) {
                if (action_of(e) != Action.NONE) {
                    game.set_screen(new MainMenuScreen(game));
                }
                return;
            }
            var w = (!) world;
            Action action = action_of(e);

            #if DEBUG
            if (handle_debug(w, e, action)) {
                return;
            }
            #endif

            if (pause != null) {
                handle_pause(w, action);
                return;
            }

            if (inventory_view.is_open) {
                inventory_view.handle(action, w.state.inventory);
                return;
            }

            if (is_game_over(w)) {
                if (action == Action.CONFIRM) {
                    game.set_screen(new MainMenuScreen(game));
                }
                return;
            }

            if (w.dialog.is_open) {
                w.dialog.handle(action);
                return;
            }

            switch (action) {
                case Action.CANCEL:
                    open_pause(w);
                    break;
                case Action.INVENTORY:
                    if (!w.input_locked) {
                        inventory_view.open();
                    }
                    break;
                case Action.CONFIRM:
                    w.interact();
                    break;
                default:
                    break;
            }
        }

        private bool is_game_over(World w) {
            return w.player.is_dead && w.player.lay_status == LayStatus.FALLEN && !w.scripts.is_blocking;
        }

        private void open_pause(World w) {
            string[] items = { "Resume", "Save game", "Load game", "Main menu" };
            #if DEBUG
            items += "Reload scripts";
            #endif
            var menu = new MenuList(items);
            menu.scale = 2.5f;
            // Saving mid-cutscene would lose the script's progress
            menu.enabled[PAUSE_SAVE] = !w.scripts.is_running && !w.dialog.is_open && !w.player.is_dead;
            menu.enabled[PAUSE_LOAD] = SaveGame.exists();
            pause = menu;
        }

        private void handle_pause(World w, Action action) {
            var menu = (!) pause;

            if (action == Action.CANCEL) {
                pause = null;
                return;
            }

            switch (menu.handle(action)) {
                case PAUSE_RESUME:
                    pause = null;
                    break;

                case PAUSE_SAVE:
                    try {
                        SaveGame.save(w);
                        w.toast.show("Game saved");
                    } catch (Error e) {
                        Debug.error("Save failed: " + e.message);
                        w.toast.show("Save failed!");
                    }
                    pause = null;
                    break;

                case PAUSE_LOAD:
                    game.set_screen(new GameScreen(game, true));
                    break;

                case PAUSE_MENU:
                    game.set_screen(new MainMenuScreen(game));
                    break;

                case PAUSE_RELOAD:
                    w.scripts.reload_libraries();
                    ItemRegistry.reload();
                    Character.clear_cache();
                    w.toast.show("Scripts reloaded");
                    pause = null;
                    break;

                default:
                    break;
            }
        }

        private void render_notice() {
            if (notice == null || notice_timer <= 0) {
                return;
            }
            const float SCALE = 1.5f;
            string[] lines = wrap_text((!) notice, 50);
            if (lines.length > 8) {
                lines = lines[0:8];
            }
            float line_h = GLYPH * SCALE + 4;
            float h = lines.length * line_h + 16;
            var r = Rect(12, VIEW_HEIGHT - h - 12, VIEW_WIDTH - 24, h);
            uint8 alpha = (uint8) (float.min(notice_timer / 0.5f, 1) * 230);
            renderer.fill_rect(r, Color(16, 16, 32, alpha));
            renderer.draw_rect(r, notice_color.with_alpha(alpha));
            for (int i = 0; i < lines.length; i++) {
                renderer.text(r.x + 10, r.y + 8 + i * line_h, lines[i], SCALE, notice_color.with_alpha(alpha));
            }
        }

        #if DEBUG
        private bool handle_debug(World w, Event e, Action action) {
            if (action == Action.DEBUG) {
                w.debug_draw = !w.debug_draw;
                return true;
            }

            if (e.type == EventType.MOUSE_BUTTON_DOWN && (uint32) e.button.which != uint32.MAX && w.map != null) {
                var m = (!) w.map;
                Vector2 world_pos = w.camera.screen_to_world(e.button.x, e.button.y);
                MapCoord target = m.tile_of(world_pos);
                MapPath? path = m.find_path(w.player.tile(m), target);

                if (e.button.button == 1) {
                    w.debug_draw = true;
                    w.debug_path = path;
                    Debug.info("Tile %d,%d: %s".printf(target.x, target.y, path != null ? "reachable" : "unreachable"));
                } else if (e.button.button == 3 && path != null && !w.input_locked) {
                    w.player.follow((!) path);
                }
                return true;
            }

            return false;
        }
        #endif

        public override void render(float dt) {
            if (world == null) {
                string msg = "Failed to start the game (see log)";
                renderer.text((VIEW_WIDTH - Renderer.text_width(msg)) / 2, VIEW_HEIGHT / 2, msg, 2, Color(255, 100, 100));
                return;
            }
            var w = (!) world;

            bool frozen = pause != null || inventory_view.is_open;
            w.render(frozen ? 0 : dt);

            if (is_game_over(w)) {
                renderer.fill_rect(Rect(0, 0, VIEW_WIDTH, VIEW_HEIGHT), Color(60, 0, 0, 140));
                string over = "YOU DIED";
                renderer.text_shadow((VIEW_WIDTH - Renderer.text_width(over, 5)) / 2, 180, over, 5, Color(255, 80, 80));
                string hint = "Press Enter";
                renderer.text_shadow((VIEW_WIDTH - Renderer.text_width(hint)) / 2, 260, hint);
            }

            inventory_view.render(renderer, w.state.inventory, w.player.health);

            if (pause != null) {
                renderer.fill_rect(Rect(0, 0, VIEW_WIDTH, VIEW_HEIGHT), Color(0, 0, 0, 160));
                string title = "PAUSED";
                renderer.text_shadow((VIEW_WIDTH - Renderer.text_width(title, 4)) / 2, 120, title, 4);
                ((!) pause).render(renderer, VIEW_WIDTH / 2, 200);
            }

            w.toast.render(renderer);
            render_notice();

            if (w.screenshot_path != null) {
                game.screenshot_path = w.screenshot_path;
                w.screenshot_path = null;
            }
        }
    }
}
