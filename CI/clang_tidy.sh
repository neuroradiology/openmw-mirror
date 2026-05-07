#!/usr/bin/env bash

if [[ ${CTCACHE_SKIP:-0} -ne 0 ]]
then exit 0
fi

CTCACHE_CLANG_TIDY="${CTCACHE_CLANG_TIDY:-/usr/bin/clang-tidy}"

if [[ ${CTCACHE_DISABLE:-0} -ne 0 ]]
then "${CTCACHE_CLANG_TIDY}" "${CTCACHE_CLANG_TIDY_OPTS[@]}" "${@}"
else ${CTCACHE_PYTHON_SCRIPT} ${CTCACHE_CLANG_TIDY} "${CTCACHE_CLANG_TIDY_OPTS[@]}" "${@}"
fi
