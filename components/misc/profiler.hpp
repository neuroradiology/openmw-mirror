#ifndef COMPONENTS_MISC_PROFILER_H
#define COMPONENTS_MISC_PROFILER_H

#ifdef TRACY_ENABLE
#include <osg/Drawable>
#include <osg/GL>
#include <osg/GLExtensions>
#include <osg/GLU>
#include <tracy/Tracy.hpp>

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
        GpuCtx(osg::GLExtensions* ext)
            : m_context(tracy::GetGpuCtxCounter().fetch_add(1, std::memory_order_relaxed))
            , m_head(0)
            , m_tail(0)
            , mExt(ext)
        {
            using namespace tracy;
            assert(m_context != 255);

            mExt->glGenQueries(QueryCount, m_query);

            int64_t tgpu;
            mExt->glGetInteger64v(GL_TIMESTAMP, &tgpu);
            int64_t tcpu = tracy::Profiler::GetTime();

            GLint bits;
            mExt->glGetQueryiv(GL_TIMESTAMP, GL_QUERY_COUNTER_BITS_ARB, &bits);

            const float period = 1.f;
            const auto thread = GetThreadHandle();
            TracyLfqPrepare(QueueType::GpuNewContext);
            MemWrite(&item->gpuNewContext.cpuTime, tcpu);
            MemWrite(&item->gpuNewContext.gpuTime, tgpu);
            MemWrite(&item->gpuNewContext.thread, thread);
            MemWrite(&item->gpuNewContext.period, period);
            MemWrite(&item->gpuNewContext.context, m_context);
            MemWrite(&item->gpuNewContext.flags, uint8_t(0));
            MemWrite(&item->gpuNewContext.type, GpuContextType::OpenGl);

#ifdef TRACY_ON_DEMAND
            tracy::GetProfiler().DeferItem(*item);
#endif

            TracyLfqCommit;
        }

        void Name(const char* name, uint16_t len)
        {
            using namespace tracy;

            auto ptr = (char*)tracy::tracy_malloc(len);
            memcpy(ptr, name, len);

            TracyLfqPrepare(QueueType::GpuContextName);
            MemWrite(&item->gpuContextNameFat.context, m_context);
            MemWrite(&item->gpuContextNameFat.ptr, (uint64_t)ptr);
            MemWrite(&item->gpuContextNameFat.size, len);
#ifdef TRACY_ON_DEMAND
            tracy::GetProfiler().DeferItem(*item);
#endif
            TracyLfqCommit;
        }

        void Collect()
        {
            using namespace tracy;

            ZoneScopedC(Color::Red4);

            if (m_tail == m_head)
                return;

#ifdef TRACY_ON_DEMAND
            if (!tracy::GetProfiler().IsConnected())
            {
                m_head = m_tail = 0;
                return;
            }
#endif

            while (m_tail != m_head)
            {
                GLint available;
                mExt->glGetQueryObjectiv(m_query[m_tail], GL_QUERY_RESULT_AVAILABLE, &available);
                if (!available)
                    return;

                uint64_t time;
                mExt->glGetQueryObjectui64v(m_query[m_tail], GL_QUERY_RESULT, &time);

                TracyLfqPrepare(QueueType::GpuTime);
                MemWrite(&item->gpuTime.gpuTime, (int64_t)time);
                MemWrite(&item->gpuTime.queryId, (uint16_t)m_tail);
                MemWrite(&item->gpuTime.context, m_context);
                TracyLfqCommit;

                m_tail = (m_tail + 1) % QueryCount;
            }
        }

        tracy_force_inline unsigned int NextQueryId()
        {
            const auto id = m_head;
            m_head = (m_head + 1) % QueryCount;
            assert(m_head != m_tail);
            return id;
        }

        tracy_force_inline unsigned int TranslateOpenGlQueryId(unsigned int id)
        {
            return m_query[id];
        }

        tracy_force_inline uint8_t GetId() const
        {
            return m_context;
        }

    private:
        unsigned int m_query[QueryCount];
        uint8_t m_context;

        unsigned int m_head;
        unsigned int m_tail;
        osg::GLExtensions* mExt;
    };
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
