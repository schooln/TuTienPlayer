#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")"
export ANDROID_HOME=${ANDROID_HOME:-$HOME/Android/Sdk}
export PATH="$HOME/.cargo/bin:$ANDROID_HOME/ndk/28.2.13676358/toolchains/llvm/prebuilt/linux-x86_64/bin:$PATH"
build_native() {
    local target=$1 abi=$2 cc=$3
    local key=${target//-/_}
    export "CC_$key=${cc}24-clang" "AR_$key=llvm-ar" "CARGO_TARGET_${key^^}_LINKER=${cc}24-clang"
    cargo build --manifest-path ../backend/Cargo.toml --locked --lib --release --target "$target"
    mkdir -p "src/main/jniLibs/$abi"
    llvm-strip -o "src/main/jniLibs/$abi/libtutien.so" "../backend/target/$target/release/libtutien.so"
}
build_native x86_64-linux-android x86_64 x86_64-linux-android
build_native aarch64-linux-android arm64-v8a aarch64-linux-android
build_native armv7-linux-androideabi armeabi-v7a armv7a-linux-androideabi
bash ../android/gradlew -p . assembleRelease
