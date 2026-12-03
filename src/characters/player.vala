using Carol.Utils;
using Carol.Utils.Render;
using Carol.Utils.Math;
using Carol.Utils.Assets;
using Carol.Maps;

namespace Carol.Characters {
    public delegate bool OverlapCheck(Rect r);

    public class Player : Character {
        public const int MAX_HEALTH = 100;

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

        public bool blocked { get; set; default = false; }

        public Player(Renderer renderer) throws AssetError {
            var spec = CharacterSpec.resolve("carol");
            base(renderer, "player", spec);
            display_name = spec.display_name ?? "Carol";
        }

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
            Vector2 velocity = input.normalize().scalar(speed * dt);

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

        public Vector2 interaction_point() {
            return feet.add(facing.vector().scalar(20));
        }
    }
}
