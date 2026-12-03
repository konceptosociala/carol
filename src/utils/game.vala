using SDL;
using SDL.Timer;
using SDL.Video;
using SDL.Events;

using Carol.Screens;
using Carol.Utils.Render;

namespace Carol.Utils {
    public class Game : Object {
        public Window window { get; construct; }
        public Renderer renderer { get; construct; }
        public ScreenManager screen_manager { get; private set; }
        private bool running = true;
        public string? screenshot_path = null;

        public Game(
            string title,
            int width,
            int height,
            WindowFlags window_flags
        ) {
            Window? w;
            SDL.Render.Renderer? r;

            SDL.Render.create_window_and_renderer(
                title,
                width,
                height,
                window_flags,
                out w,
                out r
            );

            assert(w != null);
            assert(r != null);

            Object (
                window: (!) w,
                renderer: new Renderer((!) r)
            );

            SDL.Render.set_render_logical_presentation(
                renderer.sdl,
                VIEW_WIDTH,
                VIEW_HEIGHT,
                SDL.Render.RendererLogicalPresentation.LETTERBOX
            );

            screen_manager = new ScreenManager(this);
        }

        public void run() {
            Input.init();
            init();
            loop();
            shutdown();
        }

        protected virtual void init() {}
        protected virtual void update(float dt) {}
        protected virtual void render(float dt) {}
        protected virtual void shutdown() {}

        public void set_screen(Screen screen) {
            screen_manager.request(screen);
        }

        public void quit() {
            running = false;
        }

        private void loop() {
            Event e;
            uint64 last = get_ticks();

            while (running) {
                screen_manager.apply_pending();

                while (poll_event(out e)) {
                    if (e.type == EventType.QUIT)
                        running = false;

                    int win_w, win_h;
                    SDL.Render.get_current_render_output_size(renderer.sdl, out win_w, out win_h);
                    Input.process(e, win_w, win_h);

                    SDL.Render.convert_event_to_render_coordinates(renderer.sdl, ref e);

                    on_event(e);
                    screen_manager.current_screen.on_event(e);
                }

                uint64 now = get_ticks();
                // Clamp to avoid huge steps after a stall (e.g. map loading)
                float dt = float.min((now - last) / 1000.0f, 0.1f);
                last = now;

                update(dt);
                screen_manager.current_screen.update(dt);

                SDL.Render.set_render_draw_color(renderer.sdl, 0, 0, 0, 255);
                SDL.Render.render_clear(renderer.sdl);

                render(dt);
                screen_manager.current_screen.render(dt);
                Input.render_touch(renderer);
                save_screenshot();

                SDL.Render.render_present(renderer.sdl);
            }
        }

        protected virtual void on_event(Event e) {}

        private void save_screenshot() {
            if (screenshot_path == null) {
                return;
            }
            SDL.Surface.Surface? shot = SDL.Render.render_read_pixels(renderer.sdl, null);
            if (shot != null) {
                SDL.Surface.save_png((!) shot, (!) screenshot_path);
                SDL.Surface.destroy_surface((!) shot);
                Debug.info("Screenshot: " + (!) screenshot_path);
            }
            screenshot_path = null;
        }
    }

    public class ScreenManager {
        private unowned Game game;
        private Screen? _current_screen = null;

        private Screen? pending = null;

        public Screen current_screen {
            get { return (!) _current_screen; }
        }

        public void request(Screen screen) {
            pending = screen;
        }

        public void apply_pending() {
            if (pending == null) {
                return;
            }
            if (_current_screen != null) {
                ((!) _current_screen).shutdown();
            }
            _current_screen = pending;
            pending = null;
            ((!) _current_screen).init();
        }

        public ScreenManager(Game game) {
            this.game = game;
        }
    }
}
