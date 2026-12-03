using Carol.Utils.Math;
using Carol.Utils.Render;

namespace Carol.Utils {
    public class Camera {
        public Vector2 position = Vector2.ZERO;
        public float zoom = 1.0f;

        public float view_width { get { return VIEW_WIDTH / zoom; } }
        public float view_height { get { return VIEW_HEIGHT / zoom; } }

        public void follow(Vector2 target, float map_width, float map_height) {
            position.x = clamp_axis(target.x - view_width / 2, map_width, view_width);
            position.y = clamp_axis(target.y - view_height / 2, map_height, view_height);

            // Snap to whole world pixels: avoids seams between tiles
            position.x = GLib.Math.roundf(position.x);
            position.y = GLib.Math.roundf(position.y);
        }

        private static float clamp_axis(float value, float map_size, float view_size) {
            if (map_size <= view_size) {
                return -(view_size - map_size) / 2;
            }
            return float.max(0, float.min(value, map_size - view_size));
        }

        public Vector2 screen_to_world(float x, float y) {
            return Vector2(x / zoom + position.x, y / zoom + position.y);
        }

        public Vector2 to_view(Vector2 world) {
            return world.sub(position);
        }

        public Rect rect_to_view(Rect world) {
            return world.offset(-position.x, -position.y);
        }

        public void begin(Renderer renderer) {
            renderer.set_scale(zoom);
        }

        public void end(Renderer renderer) {
            renderer.set_scale(1.0f);
        }
    }
}
