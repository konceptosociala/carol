#if DEBUG
using SDL.Events;
using Carol.Utils;

namespace Carol.Screens {
    // Replays CAROL_EDITOR_SCRIPT in the map editor, one command per line:
    //   tap X Y | drag X1 Y1 X2 Y2 | text STRING | key return|escape
    //   wait SECONDS | shot FILE.png | quit
    public class EditorDriver {
        private string[] lines;
        private int next = 0;
        private float delay = 0.3f;
        private CarolGame game;

        public EditorDriver(CarolGame game, string script) {
            this.game = game;
            this.lines = script.split("\n");
        }

        public static EditorDriver? from_env(CarolGame game) {
            string? path = Environment.get_variable("CAROL_EDITOR_SCRIPT");
            if (path == null) {
                return null;
            }
            try {
                string text;
                FileUtils.get_contents((!) path, out text);
                return new EditorDriver(game, text);
            } catch (Error e) {
                Debug.error("Editor script: " + e.message);
                return null;
            }
        }

        public void update(float dt) {
            delay -= dt;
            while (delay <= 0 && next < lines.length) {
                string line = lines[next++].strip();
                if (line.length == 0 || line.has_prefix("#")) {
                    continue;
                }
                run(line);
            }
        }

        private void run(string line) {
            string[] a = line.split(" ", 2);
            string arg = a.length > 1 ? a[1] : "";
            string[] n = arg.split(" ");
            switch (a[0]) {
                case "tap":
                    mouse(EventType.MOUSE_BUTTON_DOWN, float.parse(n[0]), float.parse(n[1]));
                    mouse(EventType.MOUSE_BUTTON_UP, float.parse(n[0]), float.parse(n[1]));
                    delay = 0.2f;
                    break;
                case "drag":
                    float x1 = float.parse(n[0]), y1 = float.parse(n[1]);
                    float x2 = float.parse(n[2]), y2 = float.parse(n[3]);
                    mouse(EventType.MOUSE_BUTTON_DOWN, x1, y1);
                    for (int i = 1; i <= 10; i++) {
                        mouse(EventType.MOUSE_MOTION, x1 + (x2 - x1) * i / 10, y1 + (y2 - y1) * i / 10);
                    }
                    mouse(EventType.MOUSE_BUTTON_UP, x2, y2);
                    delay = 0.2f;
                    break;
                case "text":
                    Event e = {};
                    e.type = EventType.TEXT_INPUT;
                    e.text.text = arg;
                    game.screen_manager.current_screen.on_event(e);
                    break;
                case "key":
                    Event e = {};
                    e.type = EventType.KEY_DOWN;
                    e.key.scancode = arg == "escape" ? SDL.Keyboard.Scancode.ESCAPE : SDL.Keyboard.Scancode.RETURN;
                    e.key.down = true;
                    game.screen_manager.current_screen.on_event(e);
                    delay = 0.2f;
                    break;
                case "wait":
                    delay = float.parse(arg);
                    break;
                case "shot":
                    game.screenshot_path = arg;
                    delay = 0.2f;
                    break;
                case "quit":
                    game.quit();
                    break;
                default:
                    Debug.error("Editor script: unknown command " + line);
                    break;
            }
        }

        // Events go straight to the screen, already in view coordinates
        private void mouse(EventType type, float x, float y) {
            Event e = {};
            e.type = type;
            if (type == EventType.MOUSE_MOTION) {
                e.motion.x = x;
                e.motion.y = y;
            } else {
                e.button.x = x;
                e.button.y = y;
                e.button.button = 1;
                e.button.down = type == EventType.MOUSE_BUTTON_DOWN;
            }
            game.screen_manager.current_screen.on_event(e);
        }
    }
}
#endif
