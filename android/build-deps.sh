#!/bin/sh
# Cross-compiles the game's dependencies for Android with the NDK.
#
#   android/build-deps.sh                 # all ABIs
#   ABIS=x86_64 android/build-deps.sh     # just the emulator one
#
# Sources are downloaded once (pinned versions, checked by SHA-256) into
# android/build/src, libraries are installed into android/build/deps/<abi>.
set -eu
cd "$(dirname "$0")"
. ./env.sh

SRC="$BUILD_ROOT/src"
mkdir -p "$SRC"

fetch() { # name url sha256
    archive="$SRC/$(basename "$2")"
    if [ ! -f "$archive" ]; then
        echo "Downloading $1"
        curl -fL --retry 3 -o "$archive.part" "$2"
        mv "$archive.part" "$archive"
    fi
    echo "$3  $archive" | sha256sum -c --quiet
    if [ ! -d "$SRC/$1" ]; then
        tar -xf "$archive" -C "$SRC"
    fi
}

fetch SDL3-$SDL_VERSION \
    "https://github.com/libsdl-org/SDL/releases/download/release-$SDL_VERSION/SDL3-$SDL_VERSION.tar.gz" \
    "$SDL_SHA256"
fetch glib-$GLIB_VERSION \
    "https://download.gnome.org/sources/glib/${GLIB_VERSION%.*}/glib-$GLIB_VERSION.tar.xz" \
    "$GLIB_SHA256"
fetch libgee-$GEE_VERSION \
    "https://download.gnome.org/sources/libgee/${GEE_VERSION%.*}/libgee-$GEE_VERSION.tar.xz" \
    "$GEE_SHA256"
fetch libxml2-$XML_VERSION \
    "https://download.gnome.org/sources/libxml2/${XML_VERSION%.*}/libxml2-$XML_VERSION.tar.xz" \
    "$XML_SHA256"

[ "$ABIS" = none ] && exit 0
for abi in $ABIS; do
    abi_setup "$abi"
    prefix="$BUILD_ROOT/deps/$abi"
    work="$BUILD_ROOT/work/$abi"
    mkdir -p "$prefix/lib/pkgconfig" "$work"
    cross="$work/cross.ini"
    write_cross_file "$cross" "$prefix"

    # zlib is part of the NDK
    cat > "$prefix/lib/pkgconfig/zlib.pc" <<PC
Name: zlib
Description: zlib from the Android NDK
Version: 1.3
Libs: -lz
Cflags:
PC

    if [ ! -f "$prefix/lib/libSDL3.so" ]; then
        echo "== SDL3 ($abi)"
        cmake -S "$SRC/SDL3-$SDL_VERSION" -B "$work/sdl" -G Ninja \
            -DCMAKE_TOOLCHAIN_FILE="$NDK/build/cmake/android.toolchain.cmake" \
            -DANDROID_ABI="$abi" -DANDROID_PLATFORM="android-$API" \
            -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$prefix" \
            -DSDL_SHARED=ON -DSDL_STATIC=OFF -DSDL_TEST_LIBRARY=OFF -DSDL_TESTS=OFF \
            -DSDL_EXAMPLES=OFF
        cmake --build "$work/sdl"
        cmake --install "$work/sdl"
    fi

    if [ ! -f "$prefix/lib/libglib-2.0.a" ]; then
        echo "== GLib ($abi)"
        rm -rf "$work/glib"
        meson setup "$work/glib" "$SRC/glib-$GLIB_VERSION" \
            --cross-file "$cross" --prefix "$prefix" --libdir lib \
            --buildtype release --default-library static \
            -Dtests=false -Dintrospection=disabled -Dnls=disabled \
            -Dlibmount=disabled -Dselinux=disabled -Dxattr=false \
            -Dman-pages=disabled -Ddocumentation=false -Dsysprof=disabled \
            -Dlibelf=disabled -Dglib_debug=disabled \
            -Dlibffi:tests=false -Dpcre2:test=false -Dpcre2:grep=false
        meson install -C "$work/glib" --quiet
    fi

    if [ ! -f "$prefix/lib/libxml2.a" ]; then
        echo "== libxml2 ($abi)"
        rm -rf "$work/libxml2"
        meson setup "$work/libxml2" "$SRC/libxml2-$XML_VERSION" \
            --cross-file "$cross" --prefix "$prefix" --libdir lib \
            --buildtype release --default-library static \
            -Dpython=disabled -Dicu=disabled -Dzlib=disabled \
            -Dreadline=disabled -Dhistory=disabled -Dlegacy=disabled \
            -Dmodules=disabled -Dthreads=enabled
        meson install -C "$work/libxml2" --quiet
    fi

    if [ ! -f "$prefix/lib/libgee-0.8.a" ]; then
        echo "== libgee ($abi)"
        rm -rf "$work/libgee"
        mkdir -p "$work/libgee"
        (
            cd "$work/libgee"
            PKG_CONFIG_LIBDIR="$prefix/lib/pkgconfig" PKG_CONFIG_PATH="" \
            CC="$CC" AR="$AR" RANLIB="$RANLIB" CFLAGS="-O2 -fPIC -w" \
            "$SRC/libgee-$GEE_VERSION/configure" --host="$TRIPLE" --prefix="$prefix" \
                --disable-shared --enable-static --disable-introspection --disable-doc \
                VALAC=/bin/false >/dev/null
            make -j"$(nproc)" >/dev/null
            make install >/dev/null
        )
    fi
done
echo "Dependencies ready in $BUILD_ROOT/deps"
