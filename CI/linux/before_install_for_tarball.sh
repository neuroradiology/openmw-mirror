#!/bin/bash -ex

. ./CI/linux/deps_versions.sh

pipx install aqtinstall && pipx ensurepath

~/.local/bin/aqt install-qt linux desktop $QT_VER gcc_64 -m all -O /tmp/QT

curl "https://gitlab.com/ssunday/openmw-deps/-/raw/vcpkg-7db0ea75b29c043b70772bf14c16cd05b07fbd1d/linux/${VCPKG_FILE}-${VCPKG_TAG}-manifest.txt?ref_type=heads" -o openmw-manifest.txt

{ read -r URL && read -r HASH FILE; } < openmw-manifest.txt

curl -fSL -R -J $URL -o $FILE
echo "${HASH:?}  ${FILE:?}" | sha512sum -c
7z x -y -snld -o/tmp/openmw-deps-pre $FILE && \
    mv /tmp/openmw-deps-pre/*/ /tmp/openmw-deps/ && \
    rmdir /tmp/openmw-deps-pre

# need -snld due to `Dangerous symbolic link path was ignored` against `systemd` package and `dbus.service`
