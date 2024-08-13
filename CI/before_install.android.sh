#!/bin/sh -ex

# Download NDK and unzip
wget -q https://dl.google.com/android/repository/android-ndk-${NDK_VERSION}-linux.zip && unzip android-ndk-${NDK_VERSION}-linux.zip -d /

# Download Prebuilt Libraries and extract
wget -c https://gitlab.com/openmw/openmw-deps/-/raw/main/android/openmw-android-deps-${LIBRARIES_DATE}.tar.xz -O - | tar -xJ -C /android-ndk-${NDK_VERSION}/toolchains/llvm/prebuilt/linux-x86_64/sysroot/usr

