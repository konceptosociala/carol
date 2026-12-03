# Carol

A small top-down 2D RPG about Carol, who returns to Yellow Town after
receiving a letter from her old friend Julia.

Written in Vala with SDL3.

## Requirements

- Meson and Ninja
- Vala compiler (`valac`) and a C compiler
- SDL 3.4 or newer
- GLib, libgee 0.8, libxml2, zlib

### Linux

```sh
# Arch
sudo pacman -S meson vala sdl3 libgee libxml2 zlib

# Fedora
sudo dnf install meson vala gcc SDL3-devel libgee-devel libxml2-devel zlib-devel

# Debian / Ubuntu
sudo apt install meson valac gcc libsdl3-dev libgee-0.8-dev libxml2-dev zlib1g-dev
```

If your distribution ships SDL older than 3.4, build SDL from source.

### macOS

```sh
brew install meson vala sdl3 libgee libxml2 pkg-config
```

### Windows

Install [MSYS2](https://www.msys2.org/) and run the following in the
**MSYS2 UCRT64** shell:

```sh
pacman -S git mingw-w64-ucrt-x86_64-{gcc,meson,vala,pkgconf,sdl3,libgee,libxml2,zlib}
```

## Build and run

```sh
git clone --recurse-submodules https://github.com/konceptosociala/carol
cd carol
meson setup build
meson compile -C build
./build/carol
```

If you cloned without `--recurse-submodules`, first run
`git submodule update --init`.

The game looks for its data in `assets/` next to the build folder,
so run it from the build folder as shown above.

## Controls

| Key | Action |
|---|---|
| Arrows / WASD | Move |
| Enter / Space / Z / E | Talk, interact, confirm |
| Tab / I | Inventory |
| Esc | Pause menu (save, load) |
