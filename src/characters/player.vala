using Carol.Utils;
using Carol.Utils.Render;
using Carol.Utils.Math;
using Carol.Utils.Assets;
using Carol.Maps;

namespace Carol.Characters {

    /** Returns true if a character's hitbox at `r` would overlap another character. */
    public delegate bool OverlapCheck(Rect r);

    public class Player : Character {
        public const int MAX_HEALTH = 100;
        public const string SPRITE = "anim/carol.png";

        private int _health = MAX_HEALTH;
        public int health {
            get { return _health; }
            set {
                _health = value.clamp(0, MAX_HEALTH);
                if (is_dead) {
                    fall();
                }
            }
        }
        public bool is_dead { get { return health <= 0; } }

        /** Set by scripts with player_block()/player_unblock(). */
        public bool blocked { get; set; default = false; }

        public Player(Renderer renderer) throws AssetError {
            base(renderer, "player", SPRITE);
            display_name = "Carol";
        }

        /**
         * Keyboard-driven movement. `input_enabled` is false while a cutscene,
         * dialog or menu owns the input; scripted paths still work then.
         */
        public void update_player(float dt, Map map, bool input_enabled, OverlapCheck overlaps) {
            if (is_following) {
                update_path(dt, map);
                return;
            }

            is_walking = false;

            if (!input_enabled || blocked || lay_status != LayStatus.STANDING) {
                return;
            }

            var input = Vector2.ZERO;
            if (Input.left_held()) input.x -= 1;
            if (Input.right_held()) input.x += 1;
            if (Input.up_held()) input.y -= 1;
            if (Input.down_held()) input.y += 1;

            if (input.is_zero()) {
                return;
            }

            facing = Direction.from_vector(input, facing);
            Vector2 velocity = input.normalize().scalar(WALK_SPEED * dt);

            // Move each axis separately so the player slides along walls
            bool moved = false;
            if (velocity.x != 0) {
                Rect next = hitbox.offset(velocity.x, 0);
                if (map.is_rect_free(next) && !overlaps(next)) {
                    position.x += velocity.x;
                    moved = true;
                }
            }
            if (velocity.y != 0) {
                Rect next = hitbox.offset(0, velocity.y);
                if (map.is_rect_free(next) && !overlaps(next)) {
                    position.y += velocity.y;
                    moved = true;
                }
            }

            is_walking = moved;
        }

        /** The point in front of the player used to interact with things. */
        public Vector2 interaction_point() {
            return feet.add(facing.vector().scalar(20));
        }
    }
}
