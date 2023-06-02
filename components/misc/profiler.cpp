#include "profiler.hpp"

#ifdef TRACY_ENABLE
#include <osg/Camera>
#include <osg/GL>
#include <osg/GLExtensions>
#include <osg/Group>
#include <osg/RenderInfo>

#include <tracy/TracyC.h>
#endif

// Tracy GPU profiling doesn't work on Mac or IOS
#if defined(macintosh) || defined(Macintosh) || defined(__APPLE__) || defined(__MACH__)
#define OPENMW_GPU_PROFILING_ENABLED false
#else
#define OPENMW_GPU_PROFILING_ENABLED true
#endif

namespace Profiler
{
#ifdef TRACY_ENABLE

    thread_local std::unique_ptr<Profiler::GpuCtx> tracyGpuCtx_ptr;

    GpuCtx::GpuCtx(osg::GLExtensions* ext)
        : m_context(tracy::GetGpuCtxCounter().fetch_add(1, std::memory_order_relaxed))
        , m_head(0)
        , m_tail(0)
        , mExt(ext)
    {
#if OPENMW_GPU_PROFILING_ENABLED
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

    void GpuCtx::Name(const char* name, uint16_t len)
    {
#ifdef OPENMW_GPU_PROFILING_ENABLED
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
#endif
#endif
    }

    void GpuCtx::Collect()
    {
#ifdef OPENMW_GPU_PROFILING_ENABLED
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
#endif
    }

    void profileSubGraphDraw(osg::Group* root, const char cpuScopeName[], TracyCZoneCtx& tracyCtx,
        const tracy::SourceLocationData* sourceLocation)
    {

        class CameraCallbackStart : public osg::Camera::DrawCallback
        {
        public:
            CameraCallbackStart(TracyCZoneCtx& ctx, const char scope[], const tracy::SourceLocationData* sourceLocation)
                : mCtx(ctx)
                , mSourceLocation(sourceLocation)
                , mCpuScope(scope)
            {
            }
            void operator()(osg::RenderInfo& renderInfo) const override
            {
#if OPENMW_GPU_PROFILING_ENABLED
                auto state = renderInfo.getState();
                osg::GLExtensions* ext = osg::GLExtensions::Get(state->getContextID(), true);

                if (ext && tracyGpuCtx_ptr == nullptr)
                {
                    tracyGpuCtx_ptr = std::make_unique<Profiler::GpuCtx>(ext);
                }

                if (tracyGpuCtx_ptr && ext)
                {
                    using namespace tracy;
                    unsigned int queryId = tracyGpuCtx_ptr->NextQueryId();
                    ext->glQueryCounter(tracyGpuCtx_ptr->TranslateOpenGlQueryId(queryId), GL_TIMESTAMP);

                    ___tracy_emit_gpu_zone_begin(
                        { (uint64_t)mSourceLocation, uint16_t(queryId), tracyGpuCtx_ptr->GetId() });
                }
#endif
                TracyCZoneN(ctx, mCpuScope, true);
                mCtx = ctx;
            }

        protected:
            mutable bool mContextInit = false;
            TracyCZoneCtx& mCtx;
            const tracy::SourceLocationData* mSourceLocation;
            const char* mCpuScope;
        };

        class CameraCallBackEnd : public osg::Camera::DrawCallback
        {
        public:
            CameraCallBackEnd(TracyCZoneCtx& ctx)
                : mCtx(ctx)
            {
            }
            void operator()(osg::RenderInfo& renderInfo) const override
            {
#if OPENMW_GPU_PROFILING_ENABLED

                auto state = renderInfo.getState();
                osg::GLExtensions* ext = osg::GLExtensions::Get(state->getContextID(), true);

                if (tracyGpuCtx_ptr && ext)
                {
                    unsigned int queryId = tracyGpuCtx_ptr->NextQueryId();
                    ext->glQueryCounter(tracyGpuCtx_ptr->TranslateOpenGlQueryId(queryId), GL_TIMESTAMP);
                    ___tracy_emit_gpu_zone_end({ uint16_t(queryId), tracyGpuCtx_ptr->GetId() });
                }
#endif
                TracyCZoneEnd(mCtx);
            }

        protected:
            TracyCZoneCtx& mCtx;
        };

        {
            osg::ref_ptr<osg::Camera> camera = new osg::Camera;
            camera->setRenderOrder(osg::Camera::PRE_RENDER, std::numeric_limits<int>::lowest());
            root->addChild(camera);
            camera->setClearMask(0);
            camera->setInitialDrawCallback(new CameraCallbackStart(tracyCtx, cpuScopeName, sourceLocation));
        }
        {
            osg::ref_ptr<osg::Camera> camera = new osg::Camera;
            camera->setRenderOrder(osg::Camera::POST_RENDER, std::numeric_limits<int>::max());
            root->addChild(camera);
            camera->setClearMask(0);
            camera->setFinalDrawCallback(new CameraCallBackEnd(tracyCtx));
        }
    }

    void addGpuProfileCollector(osg::Group* root)
    {
        class CameraCollectGpu : public osg::Camera::DrawCallback
        {
            void operator()(osg::RenderInfo& renderInfo) const override
            {
                if (tracyGpuCtx_ptr)
                {
                    tracyGpuCtx_ptr->Collect();
                }
            }
        };

        osg::ref_ptr<osg::Camera> camera = new osg::Camera;
        camera->setRenderOrder(osg::Camera::POST_RENDER, std::numeric_limits<int>::max());
        root->addChild(camera);
        camera->setClearMask(0);
        camera->setFinalDrawCallback(new CameraCollectGpu());
    }

#endif

}
