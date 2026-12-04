#!/bin/sh
# Builds the Android APK.
#
#   android/build.sh                      # debug APK for arm64-v8a and x86_64
#   ABIS=x86_64 android/build.sh          # emulator only
#   BUILD_TYPE=release android/build.sh   # without debug tools (unsigned)
#
# Result: android/app/build/outputs/apk/<type>/
set -eu
cd "$(dirname "$0")"
. ./env.sh
BUILD_TYPE="${BUILD_TYPE:-debug}"

for abi in $ABIS; do
    if [ ! -f "$BUILD_ROOT/deps/$abi/lib/libgee-0.8.a" ]; then
        ABIS="$abi" ./build-deps.sh
    fi
done

rm -rf "$BUILD_ROOT/jniLibs"
for abi in $ABIS; do
    abi_setup "$abi"
    game="$BUILD_ROOT/game/$abi-$BUILD_TYPE"
    # Reconfigure every time: meson.build collects the source files at setup
    if [ -f "$game/build.ninja" ]; then
        meson setup --reconfigure "$game" .. >/dev/null
    else
        meson setup "$game" .. --cross-file "$BUILD_ROOT/work/$abi/cross.ini" --buildtype "$BUILD_TYPE"
    fi
    meson compile -C "$game"

    mkdir -p "$BUILD_ROOT/jniLibs/$abi"
    cp "$game/libmain.so" "$BUILD_ROOT/deps/$abi/lib/libSDL3.so" "$BUILD_ROOT/jniLibs/$abi/"
done

# SDL's Java glue and Gradle wrapper come from the SDL source release
sdl="$BUILD_ROOT/src/SDL3-$SDL_VERSION/android-project"
rm -rf "$BUILD_ROOT/sdl-java"
mkdir -p "$BUILD_ROOT/sdl-java"
cp -r "$sdl/app/src/main/java/org" "$BUILD_ROOT/sdl-java/"
if [ ! -f gradlew ]; then
    cp "$sdl/gradlew" .
    cp -r "$sdl/gradle" .
    sed -i 's/gradle-[0-9.]*-bin.zip/gradle-8.13-bin.zip/' gradle/wrapper/gradle-wrapper.properties
fi

if [ -z "${JAVA_HOME:-}" ] && [ -d /opt/android-studio/jbr ]; then
    export JAVA_HOME=/opt/android-studio/jbr
fi
echo "sdk.dir=$SDK" > local.properties

task=assembleDebug
[ "$BUILD_TYPE" = release ] && task=assembleRelease
./gradlew --console=plain -q "$task"
ls app/build/outputs/apk/*/*.apk
