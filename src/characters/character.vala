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

    public class Character : Object {
        private static Gee.HashMap<string, Texture>? sheet_cache = null;

        public string id { get; protected set; }
        public string display_name { get; set; }
        public string sprite_path { get; private set; }
        public float speed { get; set; }

        private Rect box;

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

        public Character(Renderer renderer, string id, CharacterSpec spec) throws AssetError {
            this.id = id;
            this.display_name = spec.display_name ?? id;
            this.sprite_path = spec.sprite;
            this.speed = spec.speed;
            this.box = spec.hitbox;

            Texture sheet = load_sheet(renderer, spec);

            animations = new Gee.HashMap<AnimationId, Animation>();
            animations[AnimationId.WALK_UP] = walk_animation(sheet, spec.walk_up);
            animations[AnimationId.WALK_LEFT] = walk_animation(sheet, spec.walk_left);
            animations[AnimationId.WALK_DOWN] = walk_animation(sheet, spec.walk_down);
            animations[AnimationId.WALK_RIGHT] = walk_animation(sheet, spec.walk_right);
            animations[AnimationId.FALL] = new Animation(sheet, spec.fall.tiles())
                .with_speed(spec.fall.fps)
                .with_reversed(spec.fall.reversed);
            animations[AnimationId.GETUP] = new Animation(sheet, spec.getup.tiles())
                .with_speed(spec.getup.fps)
                .with_reversed(spec.getup.reversed);
        }

        private static Animation walk_animation(Texture sheet, AnimSpec a) {
            return new Animation(sheet, a.tiles())
                .with_speed(a.fps)
                .with_looped(true);
        }

        public static void clear_cache() {
            sheet_cache = null;
        }

        private static Texture load_sheet(Renderer renderer, CharacterSpec spec) throws AssetError {
            if (sheet_cache == null) {
                sheet_cache = new Gee.HashMap<string, Texture>();
            }
            var cache = (!) sheet_cache;
            string key = "%s@%dx%d".printf(spec.sprite, spec.frame_width, spec.frame_height);

            if (!cache.has_key(key)) {
                cache[key] = new Texture.with_tiles(
                    renderer, spec.sprite, spec.frame_width, spec.frame_height, TextureFilter.NEAREST
                );
            }
            return cache[key];
        }

        public Rect hitbox {
            get {
                return Rect(position.x + box.x, position.y + box.y, box.w, box.h);
            }
        }

        public Vector2 feet {
            get { return hitbox.center(); }
        }

        public void set_feet(Vector2 p) {
            position = Vector2(
                p.x - box.x - box.w / 2,
                p.y - box.y - box.h / 2
            );
        }

        public MapCoord tile(Map map) {
            return map.tile_of(feet);
        }

        public void face_towards(Vector2 target) {
            facing = Direction.from_vector(target.sub(feet), facing);
        }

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

        public void set_fallen() {
            stop();
            lay_status = LayStatus.FALLEN;
        }

        public virtual void update(float dt, Map map) {
            update_path(dt, map);
        }

        protected void update_path(float dt, Map map) {
            if (path == null) {
                return;
            }

            var p = (!) path;
            float step = speed * dt;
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
