#ifndef COMPONENTS_MISC_PROFILER_H
#define COMPONENTS_MISC_PROFILER_H

namespace osg
{
    class GLExtensions;
    class Group;
}

#ifdef TRACY_ENABLE
#include <tracy/Tracy.hpp>
#include <tracy/TracyC.h>

#define OPENMW_PROFILE_FUNC() ZoneScopedN(__FUNCTION__)
#define OPENMW_PROFILE_SCOPE(_Name) ZoneScopedN(_Name)

namespace Profiler
{
    inline void sendFrameMark(const char* name)
    {
        tracy::Profiler::SendFrameMark(name);
    }

    class GpuCtx
    {
        friend class GpuCtxScope;

        enum
        {
            QueryCount = 64 * 1024
        };

    public:
        GpuCtx(osg::GLExtensions* ext);

        void Name(const char* name, uint16_t len);

        void Collect();

        tracy_force_inline unsigned int NextQueryId()
        {
            const auto id = m_head;
            m_head = (m_head + 1) % QueryCount;
            assert(m_head != m_tail);
            return id;
        }

        tracy_force_inline unsigned int TranslateOpenGlQueryId(unsigned int id) { return m_query[id]; }

        tracy_force_inline uint8_t GetId() const { return m_context; }

    private:
        unsigned int m_query[QueryCount];
        uint8_t m_context;

        unsigned int m_head;
        unsigned int m_tail;
        osg::GLExtensions* mExt;
    };

    // Should be added only to the root of the entire graph, so the collection is only done once per frame
    void addGpuProfileCollector(osg::Group* root);

    void profileViewerRoot(osg::Group* root, const char cpuScopeName[], TracyCZoneCtx& tracyCtx,
        const tracy::SourceLocationData* sourceLocationCPU, const tracy::SourceLocationData* sourceLocationGPU);

    void profileCamera(osg::Camera* camera, const char cpuScopeName[], TracyCZoneCtx& tracyCtx,
        const tracy::SourceLocationData* sourceLocationCPU, const tracy::SourceLocationData* sourceLocationGPU);

#define OPENMW_PROFILE_VIEWER_DRAW(_Node_, _CPU_SCOPE_, _GPU_SCOPE_)                                                   \
    static constexpr tracy::SourceLocationData TracyConcat(                                                            \
        __tracy_gpu_source_location, __LINE__){ _GPU_SCOPE_, __FUNCTION__, __FILE__, (uint32_t)__LINE__, 0 };          \
    static constexpr tracy::SourceLocationData TracyConcat(                                                            \
        __tracy_cpu_source_location, __LINE__){ _CPU_SCOPE_, __FUNCTION__, __FILE__, (uint32_t)__LINE__, 0 };          \
    static TracyCZoneCtx TracyConcat(tracyCtx, __LINE__);                                                              \
    Profiler::profileViewerRoot(_Node_, _CPU_SCOPE_, TracyConcat(tracyCtx, __LINE__),                                  \
        &TracyConcat(__tracy_cpu_source_location, __LINE__), &TracyConcat(__tracy_gpu_source_location, __LINE__));

#define OPENMW_PROFILE_CAMERA_DRAW(_Camera_, _CPU_SCOPE_, _GPU_SCOPE_)                                                 \
    static constexpr tracy::SourceLocationData TracyConcat(                                                            \
        __tracy_gpu_source_location, __LINE__){ _GPU_SCOPE_, __FUNCTION__, __FILE__, (uint32_t)__LINE__, 0 };          \
    static constexpr tracy::SourceLocationData TracyConcat(                                                            \
        __tracy_cpu_source_location, __LINE__){ _CPU_SCOPE_, __FUNCTION__, __FILE__, (uint32_t)__LINE__, 0 };          \
    static TracyCZoneCtx TracyConcat(tracyCtx, __LINE__);                                                              \
    Profiler::profileCamera(_Camera_, _CPU_SCOPE_, TracyConcat(tracyCtx, __LINE__),                                    \
        &TracyConcat(__tracy_cpu_source_location, __LINE__), &TracyConcat(__tracy_gpu_source_location, __LINE__));

}

#else
#define OPENMW_PROFILE_FUNC()
#define OPENMW_PROFILE_SCOPE(_Name)
#define OPENMW_PROFILE_SUBGRAPH_DRAW(_Node_, _CPU_SCOPE_, _GPU_SCOPE_)
namespace Profiler
{
    inline void sendFrameMark(const char* name) {}
}
#endif

#endif
