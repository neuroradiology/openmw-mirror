#!/bin/sh -ex

# Silence a git warning
git config --global advice.detachedHead false

# Elsids Android Library Patch
wget -qO- https://gitlab.com/OpenMW/openmw/-/merge_requests/4221.patch | patch -d . -p1 -t -N

mkdir -p build && cd build

cmake ../ \
-DANDROID_ABI=arm64-v8a \
-DANDROID_ALLOW_UNDEFINED_VERSION_SCRIPT_SYMBOLS=ON \
-DANDROID_CPP_FEATURES= \
-DANDROID_PLATFORM=${API} \
-DANDROID_STL=c++_shared \
-DCMAKE_BUILD_TYPE=release \
-DCMAKE_C_COMPILER_LAUNCHER=ccache \
-DCMAKE_CXX_COMPILER_LAUNCHER=ccache \
-DCMAKE_CXX_FLAGS="-fPIC -O3 -frtti -flto=thin" \
-DCMAKE_INSTALL_PREFIX=install \
-DCMAKE_TOOLCHAIN_FILE=/android-ndk-${NDK_VERSION}/build/cmake/android.toolchain.cmake \
-DBUILD_BSATOOL=0 \
-DBUILD_BULLETOBJECTTOOL=0 \
-DBUILD_ESMTOOL=0 \
-DBUILD_ESSIMPORTER=0 \
-DBUILD_LAUNCHER=0 \
-DBUILD_MWINIIMPORTER=0 \
-DBUILD_NAVMESHTOOL=0 \
-DBUILD_NIFTEST=0 \
-DBUILD_OPENCS=0 \
-DBUILD_WIZARD=0 \
-DMyGUI_LIBRARY=/android-ndk-${NDK_VERSION}/toolchains/llvm/prebuilt/linux-x86_64/sysroot/usr/lib/libMyGUIEngineStatic.a \
-DOPENMW_USE_SYSTEM_ICU=ON \
-DOPENMW_USE_SYSTEM_SQLITE3=OFF \
-DOPENMW_USE_SYSTEM_YAML_CPP=OFF \
-DOSG_STATIC=TRUE
