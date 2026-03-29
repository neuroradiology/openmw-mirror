openmw_add_executable(openmw_lua_cast_benchmark benchcasts.cpp)
target_link_libraries(openmw_lua_cast_benchmark benchmark::benchmark components)

if (UNIX AND NOT APPLE)
    target_link_libraries(openmw_lua_cast_benchmark ${CMAKE_THREAD_LIBS_INIT})
endif()

if (MSVC AND PRECOMPILE_HEADERS_WITH_MSVC)
    target_precompile_headers(openmw_lua_cast_benchmark REUSE_FROM components)
endif()

if (BUILD_WITH_CODE_COVERAGE)
    target_compile_options(openmw_lua_cast_benchmark PRIVATE --coverage)
    target_link_libraries(openmw_lua_cast_benchmark gcov)
endif()

if (WIN32)
    target_sources(openmw_lua_cast_benchmark PRIVATE ${CMAKE_SOURCE_DIR}/files/windows/other-apps.manifest)
endif()
