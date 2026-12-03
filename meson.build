project('carol', 'vala', 'c')

vapi_dir = join_paths(meson.project_source_root(), 'vapi')
add_project_arguments(['--vapidir', vapi_dir], language : 'vala')
add_project_arguments(['--enable-experimental-non-null'], language: 'vala')
add_project_arguments(['--enable-experimental'], language: 'vala')

is_android = host_machine.system() == 'android'
if is_android
    add_project_arguments(['--define=ANDROID'], language: 'vala')
endif

if get_option('buildtype') == 'debug'
    add_project_arguments(['--define=DEBUG'], language: 'vala')
    add_project_arguments(['-DDEBUG'], language: 'c')
endif

vala_sources = run_command(
    'find', 'src', '-name', '*.vala',
    check: true
).stdout().strip().split('\n')

tmx_sources = [
    'libs/tmx/src/tmx.c',
    'libs/tmx/src/tmx_err.c',
    'libs/tmx/src/tmx_hash.c',
    'libs/tmx/src/tmx_mem.c',
    'libs/tmx/src/tmx_utils.c',
    'libs/tmx/src/tmx_xml.c',
]

# libs/lua is the official Lua repository (submodule); skip the
# standalone interpreter, the test library and the single-file build.
lua_sources = run_command(
    'find', 'libs/lua', '-maxdepth', '1', '-name', 'l*.c',
    '!', '-name', 'lua.c', '!', '-name', 'ltests.c',
    check: true
).stdout().strip().split('\n')

lua_c_args = ['-w']
if host_machine.system() != 'windows'
    lua_c_args += '-DLUA_USE_POSIX'
endif

lua_lib = static_library(
    'lua',
    lua_sources,
    c_args: lua_c_args,
    include_directories: include_directories('libs/lua'),
)

# On Android everything but SDL is linked statically into libmain.so
libxml2_dep = dependency('libxml-2.0', static: is_android)
zlib_dep = dependency('zlib')

tmx_lib = static_library(
    'tmx',
    tmx_sources,
    dependencies: [libxml2_dep, zlib_dep],
    include_directories: include_directories('libs/tmx/src'),
)

game_deps = [
    dependency('glib-2.0', static: is_android),
    dependency('gobject-2.0', static: is_android),
    dependency('sdl3'),
    dependency('gee-0.8', static: is_android),
    libxml2_dep,
    zlib_dep,
    meson.get_compiler('vala').find_library('sdl3', dirs : vapi_dir),
    meson.get_compiler('vala').find_library('tmx', dirs : vapi_dir),
    meson.get_compiler('vala').find_library('lua54', dirs : vapi_dir),
    meson.get_compiler('c').find_library('m'),
]

if is_android
    # Static libgee needs GIO (GTask). Linked by file: its Vala bindings
    # would clash with our names (GLib.Action).
    glib_libdir = dependency('glib-2.0', static: true).get_variable(pkgconfig: 'libdir')
    foreach lib : ['gio-2.0', 'gmodule-2.0']
        game_deps += meson.get_compiler('c').find_library(lib, dirs: glib_libdir, static: true)
    endforeach

    # SDLActivity loads libmain.so and calls SDL_main
    shared_library(
        'main',
        vala_sources,
        dependencies: game_deps,
        c_args: ['-Dmain=SDL_main'],
        link_args: ['-llog', '-landroid'],
        include_directories: include_directories('libs/tmx/src', 'libs/lua'),
        link_with: [tmx_lib, lua_lib],
    )
else
    executable(
        'carol',
        vala_sources,
        dependencies: game_deps,
        include_directories: include_directories('libs/tmx/src', 'libs/lua'),
        link_with: [tmx_lib, lua_lib],
    )
endif
