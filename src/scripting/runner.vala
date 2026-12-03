using Carol.Utils;
using Carol.Utils.Assets;
using Carol.Gameplay;

namespace Carol.Scripting {
    public abstract class Wait {
        public virtual void tick(float dt) {}
        public abstract bool is_done(World world);
        public virtual int push_results(Lua.State L, World world) { return 0; }
    }

    public class Task {
        public unowned Lua.State thread;
        public int thread_ref;
        public string name;
        public bool blocking = true;
        public bool finished = false;
        public Wait? wait = null;

        public Task(Lua.State thread, int thread_ref, string name) {
            this.thread = thread;
            this.thread_ref = thread_ref;
            this.name = name;
        }
    }

    public class ScriptRunner {
        internal static unowned ScriptRunner? active = null;

        internal unowned World world;
        private Lua.State L;
        private Gee.ArrayList<Task> tasks = new Gee.ArrayList<Task>();

        public bool is_running { get { return tasks.size > 0; } }

        // Last print() and last script error, shown on screen in debug builds
        public string? last_print = null;
        public string? last_error = null;

        public bool is_blocking {
            get {
                foreach (var t in tasks) {
                    if (!t.finished && t.blocking) {
                        return true;
                    }
                }
                return false;
            }
        }

        public ScriptRunner(World world) {
            this.world = world;
            active = this;

            L = new Lua.State();
            L.requiref("_G", Lua.open_base, true);
            L.requiref("table", Lua.open_table, true);
            L.requiref("string", Lua.open_string, true);
            L.requiref("math", Lua.open_math, true);
            L.requiref("utf8", Lua.open_utf8, true);
            L.set_top(0);

            // Scripts only touch the game through the API: no file access
            foreach (string name in new string[] { "dofile", "loadfile" }) {
                L.push_nil();
                L.set_global(name);
            }

            Api.register(L);
            #if DEBUG
            TestApi.register(L);
            #endif
            reload_libraries();
        }

        ~ScriptRunner() {
            if (active == this) {
                active = null;
            }
        }

        public static string script_path(string name) {
            return "scripts/" + name + ".lua";
        }

        public static bool script_exists(string name) {
            return Vfs.exists(script_path(name));
        }

        public void reload_libraries() {
            foreach (string file_name in Vfs.list("scripts/lib", ".lua")) {
                string path = "scripts/lib/" + file_name;
                uint8[]? code = Vfs.read(path);
                if (code == null) {
                    continue;
                }
                if (L.load_bufferx((!) code, "@" + path, "t") != Lua.Status.OK || L.pcall(0, 0, 0) != Lua.Status.OK) {
                    report("Script library %s: %s".printf(file_name, L.to_string(-1) ?? "unknown error"));
                }
                L.set_top(0);
            }
        }

        public Task? run(string name) {
            string path = script_path(name);
            uint8[]? code = Vfs.read(path);
            if (code == null) {
                Debug.warn("Script not found: " + path);
                return null;
            }
            return start((!) code, path, name);
        }

        // Runs a file outside the game data (test scripts).
        public Task? run_file(string path, string name) {
            size_t size;
            void* data = SDL.IOStream.load_file(path, out size);
            if (data == null) {
                Debug.warn("Script not found: " + path);
                return null;
            }
            var code = new uint8[size];
            Memory.copy(code, data, size);
            SDL.StdInc.free(data);
            return start(code, path, name);
        }

        private Task? start(uint8[] code, string path, string name) {
            unowned Lua.State thread = L.new_thread();
            int thread_ref = L.ref(Lua.REGISTRYINDEX);

            if (thread.load_bufferx(code, "@" + path, "t") != Lua.Status.OK) {
                report("Script %s: %s".printf(name, thread.to_string(-1) ?? "unknown error"));
                L.unref(Lua.REGISTRYINDEX, thread_ref);
                return null;
            }

            var task = new Task(thread, thread_ref, name);
            tasks.add(task);
            Debug.trace("Script started: " + name);
            return task;
        }

        internal Task spawn_function(Lua.State from, int index, string name, bool blocking) {
            unowned Lua.State thread = L.new_thread();
            int thread_ref = L.ref(Lua.REGISTRYINDEX);

            from.push_value(index);
            from.xmove(thread, 1);

            var task = new Task(thread, thread_ref, name);
            task.blocking = blocking;
            tasks.add(task);
            return task;
        }

        internal Task? find(Lua.State L) {
            foreach (var t in tasks) {
                if ((void*) t.thread == (void*) L) {
                    return t;
                }
            }
            return null;
        }

        public void stop_all() {
            foreach (var t in tasks) {
                finish(t);
            }
            tasks.clear();
        }

        public void update(float dt) {
            active = this;

            // Tasks started during this loop (parallel branches, triggers)
            // get their first step in the same frame.
            for (int i = 0; i < tasks.size; i++) {
                var task = tasks[i];
                if (task.finished) {
                    continue;
                }

                if (task.wait != null) {
                    ((!) task.wait).tick(dt);
                    if (!((!) task.wait).is_done(world)) {
                        continue;
                    }
                }

                step(task);
            }

            var it = tasks.iterator();
            while (it.next()) {
                if (it.get().finished) {
                    it.remove();
                }
            }
        }

        private void step(Task task) {
            int nargs = 0;
            if (task.wait != null) {
                nargs = ((!) task.wait).push_results(task.thread, world);
                task.wait = null;
            }

            int nres;
            Lua.Status status = task.thread.resume(null, nargs, out nres);

            switch (status) {
                case Lua.Status.YIELD:
                    task.thread.pop(nres);
                    break;

                case Lua.Status.OK:
                    Debug.trace("Script finished: " + task.name);
                    finish(task);
                    break;

                default:
                    string msg = task.thread.to_string(-1) ?? "unknown error";
                    task.thread.traceback(task.thread, msg, 0);
                    report("Script %s failed: %s".printf(task.name, task.thread.to_string(-1) ?? msg));
                    finish(task);
                    break;
            }
        }

        private void report(string message) {
            Debug.error(message);
            last_error = message;
        }

        private void finish(Task task) {
            if (task.finished) {
                return;
            }
            task.finished = true;
            task.wait = null;
            L.unref(Lua.REGISTRYINDEX, task.thread_ref);
        }
    }

    public class TasksWait : Wait {
        private Task[] children;

        public TasksWait(Task[] children) {
            this.children = children;
        }

        public override bool is_done(World world) {
            foreach (var c in children) {
                if (!c.finished) {
                    return false;
                }
            }
            return true;
        }
    }
}
