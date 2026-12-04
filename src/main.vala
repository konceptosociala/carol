using SDL;
using SDL.Init;
using SDL.Video;

using Carol.Utils;
using Carol.Screens;

public class CarolGame : Game {
    public CarolGame() {
        #if ANDROID
        base("Carol", 640, 480, WindowFlags.FULLSCREEN);
        #elif DEBUG
        base("Carol", 1280, 960, WindowFlags.RESIZABLE);
        #else
        base("Carol", 640, 480, WindowFlags.FULLSCREEN);
        #endif
    }

    protected override void init() {
        #if DEBUG
        // CAROL_TEST=<file.lua>: skip the menu and run a test script
        if (Environment.get_variable("CAROL_EDITOR") != null) {
            string? editor_map = Environment.get_variable("CAROL_EDITOR");
            set_screen(new MapEditorScreen(this, editor_map == "" ? null : editor_map));
            return;
        }
        if (Environment.get_variable("CAROL_TEST") != null) {
            set_screen(new GameScreen(this, Environment.get_variable("CAROL_TEST_LOAD") == "1"));
            return;
        }
        #endif
        set_screen(new MainMenuScreen(this));
    }

    public static int main(string[] args) {
        #if ANDROID
        SDL.Hints.set_hint(SDL.Hints.ORIENTATIONS, "LandscapeLeft LandscapeRight");
        #endif
        Init.init(InitFlags.VIDEO | InitFlags.GAMEPAD);

        CarolGame game = new CarolGame();
        game.run();

        return 0;
    }
}
