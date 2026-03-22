#!/bin/bash -ex

. ./CI/linux/deps_versions.sh

curl "https://gitlab.com/ssunday/openmw-deps/-/raw/vcpkg-1dfb83cc9e8bcdaa64cbbdca0d4a5fad5fb33ce6/linux/${VCPKG_FILE}-linux-triplet-test-manifest.txt?ref_type=heads" -o openmw-manifest.txt

{ read -r URL && read -r HASH FILE; } < openmw-manifest.txt

curl -fSL -R -J $URL -o $FILE
echo "${HASH:?}  ${FILE:?}" | sha512sum -c
7z x -y -snld -o/tmp/openmw-deps-pre $FILE && \
    mv /tmp/openmw-deps-pre/*/ /tmp/openmw-deps/ && \
    rmdir /tmp/openmw-deps-pre

# need -snld due to `Dangerous symbolic link path was ignored` against `systemd` package and `dbus.service`
