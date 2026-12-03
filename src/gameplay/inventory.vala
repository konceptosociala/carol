using Carol.Utils;
using Carol.Utils.Assets;

namespace Carol.Gameplay {

    public class Item {
        public string id;
        public string name;
        public string description;

        public Item(string id, string name, string description) {
            this.id = id;
            this.name = name;
            this.description = description;
        }
    }

    /**
     * Item definitions from `assets/items/<id>`:
     * the first line is the name, the rest is the description.
     */
    public class ItemRegistry {
        private static Gee.HashMap<string, Item>? items = null;

        public static Item? get(string id) {
            ensure_loaded();
            return ((!) items)[id];
        }

        private static void ensure_loaded() {
            if (items != null) {
                return;
            }

            var map = new Gee.HashMap<string, Item>();
            string dir_path = get_asset_path("items");

            try {
                var dir = Dir.open(dir_path);
                string? file_name;
                while ((file_name = dir.read_name()) != null) {
                    string id = (!) file_name;
                    string contents;
                    FileUtils.get_contents(Path.build_filename(dir_path, id), out contents);

                    string[] lines = contents.strip().split("\n", 2);
                    string name = lines.length > 0 ? lines[0].strip() : id;
                    string description = lines.length > 1 ? lines[1].strip() : "";
                    map[id] = new Item(id, name, description);
                }
            } catch (Error e) {
                Debug.error("Cannot read items from %s: %s".printf(dir_path, e.message));
            }

            items = map;
        }
    }

    public class ItemStack {
        public Item item;
        public int count;

        public ItemStack(Item item, int count) {
            this.item = item;
            this.count = count;
        }
    }

    /** Ordered (by pickup time) list of item stacks. */
    public class Inventory {
        public Gee.ArrayList<ItemStack> stacks { get; private set; default = new Gee.ArrayList<ItemStack>(); }

        public bool add(string id, int count = 1) {
            Item? item = ItemRegistry.get(id);
            if (item == null) {
                Debug.warn("Unknown item `%s`".printf(id));
                return false;
            }

            var stack = find(id);
            if (stack != null) {
                ((!) stack).count += count;
            } else {
                stacks.add(new ItemStack((!) item, count));
            }
            return true;
        }

        /** Removes `count` items. Returns false (and removes nothing) if there are not enough. */
        public bool remove(string id, int count = 1) {
            var stack = find(id);
            if (stack == null || ((!) stack).count < count) {
                return false;
            }

            ((!) stack).count -= count;
            if (((!) stack).count <= 0) {
                stacks.remove((!) stack);
            }
            return true;
        }

        public int count(string id) {
            var stack = find(id);
            return stack != null ? ((!) stack).count : 0;
        }

        public void clear() {
            stacks.clear();
        }

        private ItemStack? find(string id) {
            foreach (var s in stacks) {
                if (s.item.id == id) {
                    return s;
                }
            }
            return null;
        }
    }

    /** Everything about the story progress that gets saved. */
    public class GameState {
        public Inventory inventory = new Inventory();
        public Gee.HashSet<string> flags = new Gee.HashSet<string>();
        public Gee.HashMap<string, double?> vars = new Gee.HashMap<string, double?>();
        /** One-shot triggers already fired, as `map/trigger`. */
        public Gee.HashSet<string> used_triggers = new Gee.HashSet<string>();

        public double get_var(string name) {
            double? v = vars[name];
            return v != null ? (!) v : 0;
        }

        public void set_var(string name, double value) {
            vars[name] = value;
        }
    }
}
