#ifndef COMPONENTS_MISC_PROFILER_H
#define COMPONENTS_MISC_PROFILER_H

#ifdef TRACY_ENABLE
#include <source_location>
#include <tracy/Tracy.hpp>

#define OPENMW_PROFILE_FUNC() ZoneScopedN(std::source_location::current().function_name())
#define OPENMW_PROFILE_SCOPE(_Name) ZoneScopedN(_Name)

namespace Profiler
{
    inline void sendFrameMark(const char* name)
    {
        tracy::Profiler::SendFrameMark(name);
    }
}

#else
#define OPENMW_PROFILE_FUNC()
#define OPENMW_PROFILE_SCOPE(_Name)
namespace Profiler
{
    inline void sendFrameMark(const char* name) {}
}
#endif

#endif
