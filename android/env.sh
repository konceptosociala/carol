# Shared settings of the Android build scripts.

SDK="${ANDROID_HOME:-$HOME/Android/Sdk}"
NDK="${ANDROID_NDK_HOME:-$SDK/ndk/26.1.10909125}"
API=28
ABIS="${ABIS:-arm64-v8a x86_64}"
BUILD_ROOT="$(pwd)/build"

SDL_VERSION=3.4.22
SDL_SHA256=60311d7eb782ba4db8dcf29c01c25e04071973a464a31dd96016dcdbe3ec9427
GLIB_VERSION=2.90.2
GLIB_SHA256=edf473b4f5ee70a31d2410622ee605dc4a2c8c46dbc0ec53c9abbaf3960232fd
GEE_VERSION=0.20.8
GEE_SHA256=189815ac143d89867193b0c52b7dc31f3aa108a15f04d6b5dca2b6adfad0b0ee
XML_VERSION=2.15.4
XML_SHA256=98087fd181d9070724f3fbc65c7377db03038eb92bd882374daff44940138821

TOOLCHAIN="$NDK/toolchains/llvm/prebuilt/linux-x86_64"
if [ ! -d "$TOOLCHAIN" ]; then
    echo "Android NDK not found at $NDK (set ANDROID_NDK_HOME)" >&2
    exit 1
fi

abi_setup() {
    case "$1" in
        arm64-v8a) TRIPLE=aarch64-linux-android; CPU=aarch64 ;;
        x86_64) TRIPLE=x86_64-linux-android; CPU=x86_64 ;;
        armeabi-v7a) TRIPLE=armv7a-linux-androideabi; CPU=arm ;;
        x86) TRIPLE=i686-linux-android; CPU=x86 ;;
        *) echo "Unknown ABI $1" >&2; exit 1 ;;
    esac
    CC="$TOOLCHAIN/bin/$TRIPLE$API-clang"
    CXX="$TOOLCHAIN/bin/$TRIPLE$API-clang++"
    AR="$TOOLCHAIN/bin/llvm-ar"
    RANLIB="$TOOLCHAIN/bin/llvm-ranlib"
    STRIP="$TOOLCHAIN/bin/llvm-strip"
}

write_cross_file() { # path prefix
    cat > "$1" <<INI
[binaries]
c = '$CC'
cpp = '$CXX'
ar = '$AR'
ranlib = '$RANLIB'
strip = '$STRIP'
pkg-config = 'pkg-config'

[properties]
pkg_config_libdir = ['$2/lib/pkgconfig']

[built-in options]
c_args = ['-fPIC']
c_link_args = ['-llog']

[host_machine]
system = 'android'
cpu_family = '$CPU'
cpu = '$CPU'
endian = 'little'
INI
}
