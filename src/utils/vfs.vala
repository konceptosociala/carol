namespace Carol.Utils.Vfs {
    [CCode (cname = "SDL_GetPathInfo", cheader_filename = "SDL3/SDL.h")]
    private extern bool sdl_get_path_info(string path, void* info);

    [CCode (cname = "SDL_GlobDirectory", cheader_filename = "SDL3/SDL.h", array_length_pos = 3.1, array_length_type = "int")]
    private extern unowned string[]? sdl_glob_directory(string path, string? pattern, uint32 flags);

    [CCode (cname = "SDL_GetPrefPath", cheader_filename = "SDL3/SDL.h")]
    private extern char* sdl_get_pref_path(string org, string app);

    private string? cached_override_root = null;
    private bool override_root_resolved = false;

    // Files in the override folder (Documents/Carol) replace the built-in assets,
    // so scripts, maps and sprites can be edited without rebuilding the game.
    public string? override_root() {
        if (override_root_resolved) {
            return cached_override_root;
        }
        override_root_resolved = true;

        string? env = Environment.get_variable("CAROL_DATA_DIR");
        if (env != null) {
            cached_override_root = env;
        } else {
            #if ANDROID
            cached_override_root = "/storage/emulated/0/Documents/Carol";
            #else
            unowned string? documents = SDL.FileSystem.get_user_folder(SDL.FileSystem.Folder.DOCUMENTS);
            if (documents != null) {
                cached_override_root = Path.build_filename((!) documents, "Carol");
            }
            #endif
        }

        if (cached_override_root != null && is_dir((!) cached_override_root)) {
            Debug.info("Override folder: " + (!) cached_override_root);
        }
        return cached_override_root;
    }

    // On Android relative paths point into the APK assets.
    public string builtin_root() {
        #if ANDROID
        return "";
        #else
        unowned string? base_path = SDL.FileSystem.get_base_path();
        if (base_path == null) {
            return "assets";
        }
        return Path.build_filename((!) base_path, "..", "assets");
        #endif
    }

    private string join(string root, string rel) {
        return root.length == 0 ? rel : Path.build_filename(root, rel);
    }

    private string[] roots() {
        string? o = override_root();
        if (o != null && is_dir((!) o)) {
            return { (!) o, builtin_root() };
        }
        return { builtin_root() };
    }

    private bool path_exists(string path) {
        return sdl_get_path_info(path, null);
    }

    private bool is_dir(string path) {
        var info = SDL.FileSystem.PathInfo();
        return sdl_get_path_info(path, &info) && info.type == SDL.FileSystem.PathType.DIRECTORY;
    }

    // Full path of the first root containing `rel`, or null.
    public string? resolve(string rel) {
        foreach (string root in roots()) {
            string path = join(root, rel);
            if (path_exists(path)) {
                return path;
            }
        }
        return null;
    }

    public bool exists(string rel) {
        return resolve(rel) != null;
    }

    public uint8[]? read(string rel) {
        string? path = resolve(rel);
        if (path == null) {
            return null;
        }

        size_t size;
        void* data = SDL.IOStream.load_file((!) path, out size);
        if (data == null) {
            Debug.error("Cannot read " + (!) path);
            return null;
        }

        var bytes = new uint8[size];
        Memory.copy(bytes, data, size);
        SDL.StdInc.free(data);
        return bytes;
    }

    public string? read_text(string rel) {
        uint8[]? bytes = read(rel);
        if (bytes == null) {
            return null;
        }
        var b = (!) bytes;
        var text = new StringBuilder.sized(b.length + 1);
        text.append_len((string) b, b.length);
        return text.str;
    }

    // Names of the files in a folder of all roots, sorted, without duplicates.
    public string[] list(string rel_dir, string? suffix = null) {
        var names = new Gee.TreeSet<string>();

        foreach (string root in roots()) {
            string dir = join(root, rel_dir);
            unowned string[]? entries = sdl_glob_directory(dir, null, 0);
            if (entries == null) {
                continue;
            }

            foreach (unowned string entry in (!) entries) {
                if (entry.contains("/")) {
                    continue;
                }
                if (suffix == null || entry.has_suffix((!) suffix)) {
                    names.add(entry);
                }
            }
            SDL.StdInc.free((void*) entries);
        }

        return names.to_array();
    }

    // Writable folder for saves.
    public string pref_path() {
        char* p = sdl_get_pref_path("", "carol");
        if (p == null) {
            return Path.build_filename(Environment.get_user_data_dir(), "carol");
        }
        string result = ((string) p).dup();
        SDL.StdInc.free(p);
        return result;
    }
}
