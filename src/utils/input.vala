using SDL.Events;
using SDL.Keyboard;

namespace Carol.Utils.Input {

    public enum Action {
        NONE,
        UP,
        DOWN,
        LEFT,
        RIGHT,
        CONFIRM,
        CANCEL,
        INVENTORY,
        DEBUG;
    }

    /** Maps a key press event to a game action (ignores key releases). */
    public Action action_of(Event e) {
        if (e.type != EventType.KEY_DOWN) {
            return Action.NONE;
        }

        switch (e.key.scancode) {
            case Scancode.UP:
            case Scancode.W:
                return Action.UP;
            case Scancode.DOWN:
            case Scancode.S:
                return Action.DOWN;
            case Scancode.LEFT:
            case Scancode.A:
                return Action.LEFT;
            case Scancode.RIGHT:
            case Scancode.D:
                return Action.RIGHT;
            case Scancode.RETURN:
            case Scancode.KP_ENTER:
            case Scancode.SPACE:
            case Scancode.Z:
            case Scancode.E:
                if (e.key.repeat) return Action.NONE;
                return Action.CONFIRM;
            case Scancode.ESCAPE:
            case Scancode.X:
                if (e.key.repeat) return Action.NONE;
                return Action.CANCEL;
            case Scancode.TAB:
            case Scancode.I:
                if (e.key.repeat) return Action.NONE;
                return Action.INVENTORY;
            case Scancode.F1:
                if (e.key.repeat) return Action.NONE;
                return Action.DEBUG;
            default:
                return Action.NONE;
        }
    }

    public bool is_held(Scancode code) {
        unowned uint8[] state = get_keyboard_state();
        int index = (int) code;
        return index < state.length && state[index] != 0;
    }

    public bool up_held() { return is_held(Scancode.UP) || is_held(Scancode.W); }
    public bool down_held() { return is_held(Scancode.DOWN) || is_held(Scancode.S); }
    public bool left_held() { return is_held(Scancode.LEFT) || is_held(Scancode.A); }
    public bool right_held() { return is_held(Scancode.RIGHT) || is_held(Scancode.D); }
}
