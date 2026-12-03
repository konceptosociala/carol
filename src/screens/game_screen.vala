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

        private CarolGame game;
        private Renderer renderer;
        private bool from_save;

        private World? world = null;
        private InventoryView inventory_view = new InventoryView();
        private MenuList? pause = null;

        public GameScreen(CarolGame game, bool from_save) {
            this.game = game;
            this.renderer = game.renderer;
            this.from_save = from_save;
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
        /** Test mode: CAROL_TEST=<path to .lua> runs a non-blocking test script. */
        private void start_test(World w) {
            string? test = Environment.get_variable("CAROL_TEST");
            if (test == null) {
                return;
            }
            var task = w.scripts.run_file((!) test, "test");
            if (task == null) {
                Debug.error("Cannot start test " + (!) test);
                game.quit();
                return;
            }
            ((!) task).blocking = false;
        }
        #endif

        public override void update(float dt) {
            if (world == null) {
                #if DEBUG
                if (Environment.get_variable("CAROL_TEST") != null) {
                    game.quit();
                }
                #endif
                return;
            }
            var w = (!) world;

            if (w.quit_requested) {
                game.quit();
                return;
            }

            if (pause != null || inventory_view.is_open) {
                #if DEBUG
                // Keep test scripts going so they can close the menu again
                if (Environment.get_variable("CAROL_TEST") != null) {
                    w.scripts.update(dt);
                }
                #endif
                return; // The world is frozen behind menus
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

        // ---------------------------------------------------------------- //
        //  Pause menu
        // ---------------------------------------------------------------- //

        private void open_pause(World w) {
            var menu = new MenuList({ "Resume", "Save game", "Load game", "Main menu" });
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

                default:
                    break;
            }
        }

        // ---------------------------------------------------------------- //
        //  Debug tools (debug builds only)
        // ---------------------------------------------------------------- //

        #if DEBUG
        /** F1: overlay. Left click: show path to tile. Right click: walk there. */
        private bool handle_debug(World w, Event e, Action action) {
            if (action == Action.DEBUG) {
                w.debug_draw = !w.debug_draw;
                return true;
            }

            if (e.type == EventType.MOUSE_BUTTON_DOWN && w.map != null) {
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

        // ---------------------------------------------------------------- //
        //  Render
        // ---------------------------------------------------------------- //

        public override void render(float dt) {
            if (world == null) {
                string msg = "Failed to start the game (see log)";
                renderer.text((VIEW_WIDTH - Renderer.text_width(msg)) / 2, VIEW_HEIGHT / 2, msg, 2, Color(255, 100, 100));
                return;
            }
            var w = (!) world;

            // Freeze animations behind menus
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

            // Notifications stay on top of menus
            w.toast.render(renderer);

            if (w.screenshot_path != null) {
                SDL.Surface.Surface? shot = SDL.Render.render_read_pixels(renderer.sdl, null);
                if (shot != null) {
                    SDL.Surface.save_png((!) shot, (!) w.screenshot_path);
                    SDL.Surface.destroy_surface((!) shot);
                    Debug.info("Screenshot: " + (!) w.screenshot_path);
                }
                w.screenshot_path = null;
            }
        }
    }
}
