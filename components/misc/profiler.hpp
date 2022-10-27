#ifndef COMPONENTS_MISC_PROFILER_H
#define COMPONENTS_MISC_PROFILER_H
#include <tracy/Tracy.hpp>

#define OPENMW_PROFILE_FUNC() ZoneScopedN(__FUNCTION__)

#endif
