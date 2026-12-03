using SDL;
using SDL.Init;
using SDL.Video;

using Carol.Utils;
using Carol.Screens;

public class CarolGame : Game {
    public CarolGame() {
        #if DEBUG
        base("Carol", 1280, 960, WindowFlags.RESIZABLE);
        #else
        base("Carol", 640, 480, WindowFlags.FULLSCREEN);
        #endif
    }

    protected override void init() {
        #if DEBUG
        // CAROL_TEST=<file.lua>: skip the menu and run a test script
        if (Environment.get_variable("CAROL_TEST") != null) {
            set_screen(new GameScreen(this, Environment.get_variable("CAROL_TEST_LOAD") == "1"));
            return;
        }
        #endif
        set_screen(new MainMenuScreen(this));
    }

    public static int main(string[] args) {
        Init.init(InitFlags.VIDEO);

        CarolGame game = new CarolGame();
        game.run();

        return 0;
    }
}
