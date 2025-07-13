#!/bin/sh -ex

# Download NDK and unzip
curl -O https://dl.google.com/android/repository/android-ndk-${NDK_VERSION}-linux.zip && unzip android-ndk-${NDK_VERSION}-linux.zip -d /

# Download Prebuilt Libraries and extract
curl -L https://gitlab.com/openmw/openmw-deps/-/raw/main/android/openmw-android-deps-${LIBRARIES_DATE}.tar.xz | tar -xJ -C /android-ndk-${NDK_VERSION}/toolchains/llvm/prebuilt/linux-x86_64/sysroot/usr

