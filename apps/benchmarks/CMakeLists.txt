if(OPENMW_USE_SYSTEM_BENCHMARK)
    find_package(benchmark REQUIRED)
endif()

if (NOT MSVC)
    add_subdirectory(lua)
endif()

add_subdirectory(detournavigator)
add_subdirectory(esm)
add_subdirectory(settings)
