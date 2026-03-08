#!/bin/sh -ex

source ./CI/linux/deps_versions.sh

curl "https://gitlab.com/OpenMW/openmw-deps/-/raw/main/linux/${VCPKG_FILE}-${VCPKG_TAG}-manifest.txt" -o openmw-manifest.txt

{ read -r URL && read -r HASH FILE; } < openmw-manifest.txt

curl -fSL -R -J $URL -o $FILE
echo "${HASH:?}  ${FILE:?}" | sha512sum
7z x -y -o/tmp/openmw-deps-pre $FILE && \
    mv /tmp/openmw-deps-pre/*/ /tmp/openmw-deps/ && \
    rmdir /tmp/openmw-deps-pre
