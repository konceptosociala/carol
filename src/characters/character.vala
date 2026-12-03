using Carol.Utils;
using Carol.Utils.Render;
using Carol.Utils.Math;
using Carol.Utils.Assets;
using Carol.Maps;

namespace Carol.Characters {

    public enum Direction {
        UP,
        LEFT,
        DOWN,
        RIGHT;

        public static Direction? from_string(string s) {
            switch (s.down()) {
                case "up": return UP;
                case "left": return LEFT;
                case "down": return DOWN;
                case "right": return RIGHT;
                default: return null;
            }
        }

        public string to_string() {
            switch (this) {
                case UP: return "up";
                case LEFT: return "left";
                case RIGHT: return "right";
                default: return "down";
            }
        }

        public Vector2 vector() {
            switch (this) {
                case UP: return Vector2(0, -1);
                case LEFT: return Vector2(-1, 0);
                case RIGHT: return Vector2(1, 0);
                default: return Vector2(0, 1);
            }
        }

        public static Direction from_vector(Vector2 v, Direction fallback) {
            if (v.is_zero()) {
                return fallback;
            }
            if (v.x.abs() >= v.y.abs()) {
                return v.x > 0 ? RIGHT : LEFT;
            }
            return v.y > 0 ? DOWN : UP;
        }
    }

    public enum LayStatus {
        FALLING,
        FALLEN,
        GETTING_UP,
        STANDING
    }

    /**
     * Base for the player and NPCs: an LPC-style 64x64 sprite sheet,
     * a hitbox at the feet, facing, falling, and path following.
     */
    public class Character : Object {
        public const int SPRITE_SIZE = 64;
        public const float HITBOX_OFFSET_X = 18f;
        public const float HITBOX_OFFSET_Y = 44f;
        public const float HITBOX_WIDTH = 28f;
        public const float HITBOX_HEIGHT = 16f;
        public const float WALK_SPEED = 72f;

        private static Gee.HashMap<string, Texture>? sheet_cache = null;

        /** Name used by scripts (`player` or the NPC's map name). */
        public string id { get; protected set; }
        public string display_name { get; set; }
        public string sprite_path { get; private set; }

        /** Top-left corner of the sprite, in world pixels. */
        public Vector2 position = Vector2(0, 0);
        public Direction facing = Direction.DOWN;
        public LayStatus lay_status { get; protected set; default = LayStatus.STANDING; }
        public bool is_walking { get; protected set; default = false; }

        public bool is_following { get { return path != null; } }
        public bool is_lay_animating {
            get { return lay_status == LayStatus.FALLING || lay_status == LayStatus.GETTING_UP; }
        }

        private MapPath? path = null;
        private int path_index = 0;
        private Gee.HashMap<AnimationId, Animation> animations;

        public Character(Renderer renderer, string id, string sprite_path) throws AssetError {
            this.id = id;
            this.display_name = id;
            this.sprite_path = sprite_path;

            Texture sheet = load_sheet(renderer, sprite_path);

            animations = new Gee.HashMap<AnimationId, Animation>();
            foreach (var walk in new AnimationId[] { AnimationId.WALK_UP, AnimationId.WALK_LEFT, AnimationId.WALK_DOWN, AnimationId.WALK_RIGHT }) {
                animations[walk] = new Animation(sheet, walk.get_tiles())
                    .with_speed(10.0f)
                    .with_looped(true);
            }
            animations[AnimationId.FALL] = new Animation(sheet, AnimationId.FALL.get_tiles())
                .with_speed(8.0f);
            animations[AnimationId.GETUP] = new Animation(sheet, AnimationId.GETUP.get_tiles())
                .with_speed(8.0f)
                .with_reversed(true);
        }

        private static Texture load_sheet(Renderer renderer, string sprite_path) throws AssetError {
            if (sheet_cache == null) {
                sheet_cache = new Gee.HashMap<string, Texture>();
            }
            var cache = (!) sheet_cache;

            if (!cache.has_key(sprite_path)) {
                cache[sprite_path] = new Texture.with_tiles(
                    renderer, sprite_path, SPRITE_SIZE, SPRITE_SIZE, TextureFilter.NEAREST
                );
            }
            return cache[sprite_path];
        }

        // ---------------------------------------------------------------- //
        //  Geometry
        // ---------------------------------------------------------------- //

        public Rect hitbox {
            get {
                return Rect(
                    position.x + HITBOX_OFFSET_X,
                    position.y + HITBOX_OFFSET_Y,
                    HITBOX_WIDTH,
                    HITBOX_HEIGHT
                );
            }
        }

        /** Center of the hitbox: the point that "stands" on a tile. */
        public Vector2 feet {
            get { return hitbox.center(); }
        }

        public void set_feet(Vector2 p) {
            position = Vector2(
                p.x - HITBOX_OFFSET_X - HITBOX_WIDTH / 2,
                p.y - HITBOX_OFFSET_Y - HITBOX_HEIGHT / 2
            );
        }

        public MapCoord tile(Map map) {
            return map.tile_of(feet);
        }

        public void face_towards(Vector2 target) {
            facing = Direction.from_vector(target.sub(feet), facing);
        }

        // ---------------------------------------------------------------- //
        //  Actions
        // ---------------------------------------------------------------- //

        public void follow(MapPath new_path) {
            if (lay_status != LayStatus.STANDING) {
                return;
            }
            path = new_path;
            path_index = 0;
        }

        public void stop() {
            path = null;
            is_walking = false;
        }

        public void fall() {
            if (lay_status == LayStatus.STANDING || lay_status == LayStatus.GETTING_UP) {
                stop();
                lay_status = LayStatus.FALLING;
                animations[AnimationId.FALL].reset();
            }
        }

        public void get_up() {
            if (lay_status == LayStatus.FALLEN || lay_status == LayStatus.FALLING) {
                lay_status = LayStatus.GETTING_UP;
                animations[AnimationId.GETUP].reset();
            }
        }

        /** Instantly finishes the fall: used when restoring a save. */
        public void set_fallen() {
            stop();
            lay_status = LayStatus.FALLEN;
        }

        // ---------------------------------------------------------------- //
        //  Update & render
        // ---------------------------------------------------------------- //

        public virtual void update(float dt, Map map) {
            update_path(dt, map);
        }

        /** Moves along the current path. Paths ignore other characters on purpose. */
        protected void update_path(float dt, Map map) {
            if (path == null) {
                return;
            }

            var p = (!) path;
            float step = WALK_SPEED * dt;
            is_walking = true;

            while (step > 0 && path_index < p.coords.length) {
                Vector2 target = map.tile_center(p.coords[path_index]);
                Vector2 delta = target.sub(feet);
                float dist = delta.length();

                if (dist <= step) {
                    set_feet(target);
                    step -= dist;
                    path_index++;
                } else {
                    facing = Direction.from_vector(delta, facing);
                    set_feet(feet.add(delta.normalize().scalar(step)));
                    step = 0;
                }
            }

            if (path_index >= p.coords.length) {
                stop();
            }
        }

        public void render(Renderer renderer, Camera camera, float dt) throws AssetError {
            Vector2 view = camera.to_view(position);
            Vector2 at = Vector2(GLib.Math.roundf(view.x), GLib.Math.roundf(view.y));

            switch (lay_status) {
                case LayStatus.FALLING:
                    var fall = animations[AnimationId.FALL];
                    fall.render(renderer, at, 1.0f, dt);
                    if (fall.is_finished) {
                        lay_status = LayStatus.FALLEN;
                    }
                    break;

                case LayStatus.GETTING_UP:
                    var getup = animations[AnimationId.GETUP];
                    getup.render(renderer, at, 1.0f, dt);
                    if (getup.is_finished) {
                        lay_status = LayStatus.STANDING;
                        facing = Direction.DOWN;
                    }
                    break;

                case LayStatus.FALLEN:
                    var fallen = animations[AnimationId.FALL];
                    fallen.render_frame(renderer, at, fallen.length - 1, 1.0f);
                    break;

                case LayStatus.STANDING:
                    var walk = animations[AnimationId.walk(facing)];
                    if (is_walking) {
                        walk.render(renderer, at, 1.0f, dt);
                    } else {
                        walk.reset();
                        walk.render_frame(renderer, at, 0, 1.0f);
                    }
                    break;
            }
        }

        public void render_debug(Renderer renderer, Camera camera, Color color) {
            renderer.draw_rect(camera.rect_to_view(hitbox), color);
        }
    }
}
