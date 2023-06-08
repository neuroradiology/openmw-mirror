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

    class GpuCtx
    {
        enum
        {
            QueryCount = 64 * 1024
        };

    public:
        GpuCtx(osg::GLExtensions* ext);

        void name(const char* name, uint16_t len);

        void collect();

        tracy_force_inline unsigned int nextQueryId()
        {
            const auto id = mHead;
            mHead = (mHead + 1) % QueryCount;
            assert(m_head != m_tail);
            return id;
        }

        tracy_force_inline unsigned int translateOpenGlQueryId(unsigned int id) { return mQuery[id]; }

        tracy_force_inline uint8_t getId() const { return mContext; }

    private:
        unsigned int mQuery[QueryCount];
        uint8_t mContext;

        unsigned int mHead;
        unsigned int mTail;
        osg::GLExtensions* mExt;
    };

    thread_local std::unique_ptr<GpuCtx> tracyGpuCtx_ptr;

    GpuCtx::GpuCtx(osg::GLExtensions* ext)
        : mContext(tracy::GetGpuCtxCounter().fetch_add(1, std::memory_order_relaxed))
        , mHead(0)
        , mTail(0)
        , mExt(ext)
    {
#if OPENMW_GPU_PROFILING_ENABLED
        using namespace tracy;
        assert(m_context != 255);

        mExt->glGenQueries(QueryCount, mQuery);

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
        MemWrite(&item->gpuNewContext.context, mContext);
        MemWrite(&item->gpuNewContext.flags, uint8_t(0));
        MemWrite(&item->gpuNewContext.type, GpuContextType::OpenGl);

#ifdef TRACY_ON_DEMAND
        tracy::GetProfiler().DeferItem(*item);
#endif

        TracyLfqCommit;
    }

    void GpuCtx::name(const char* name, uint16_t len)
    {
#ifdef OPENMW_GPU_PROFILING_ENABLED
        using namespace tracy;

        auto ptr = (char*)tracy::tracy_malloc(len);
        memcpy(ptr, name, len);

        TracyLfqPrepare(QueueType::GpuContextName);
        MemWrite(&item->gpuContextNameFat.context, mContext);
        MemWrite(&item->gpuContextNameFat.ptr, (uint64_t)ptr);
        MemWrite(&item->gpuContextNameFat.size, len);
#ifdef TRACY_ON_DEMAND
        tracy::GetProfiler().DeferItem(*item);
#endif
        TracyLfqCommit;
#endif
#endif
    }

    void GpuCtx::collect()
    {
#ifdef OPENMW_GPU_PROFILING_ENABLED
        using namespace tracy;

        ZoneScopedC(Color::Red4);

        if (mTail == mHead)
            return;

#ifdef TRACY_ON_DEMAND
        if (!tracy::GetProfiler().IsConnected())
        {
            mHead = mTail = 0;
            return;
        }
#endif

        while (mTail != mHead)
        {
            GLint available;
            mExt->glGetQueryObjectiv(mQuery[mTail], GL_QUERY_RESULT_AVAILABLE, &available);
            if (!available)
                return;

            uint64_t time;
            mExt->glGetQueryObjectui64v(mQuery[mTail], GL_QUERY_RESULT, &time);

            TracyLfqPrepare(QueueType::GpuTime);
            MemWrite(&item->gpuTime.gpuTime, (int64_t)time);
            MemWrite(&item->gpuTime.queryId, (uint16_t)mTail);
            MemWrite(&item->gpuTime.context, mContext);
            TracyLfqCommit;

            mTail = (mTail + 1) % QueryCount;
        }
#endif
    }

    class CameraCallbackStart : public osg::Camera::DrawCallback
    {
    public:
        CameraCallbackStart(TracyCZoneCtx& ctx, const tracy::SourceLocationData* sourceLocationCPU,
            const tracy::SourceLocationData* sourceLocationGPU)
            : mCtx(ctx)
            , mSourceLocationCPU(sourceLocationCPU)
            , mSourceLocationGPU(sourceLocationGPU)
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
                unsigned int queryId = tracyGpuCtx_ptr->nextQueryId();
                ext->glQueryCounter(tracyGpuCtx_ptr->translateOpenGlQueryId(queryId), GL_TIMESTAMP);

                ___tracy_emit_gpu_zone_begin(
                    { (uint64_t)mSourceLocationGPU, uint16_t(queryId), tracyGpuCtx_ptr->getId() });
            }
#endif
            mCtx = ___tracy_emit_zone_begin((const ___tracy_source_location_data*)mSourceLocationCPU, true);
        }

    protected:
        TracyCZoneCtx& mCtx;
        const tracy::SourceLocationData* mSourceLocationCPU;
        const tracy::SourceLocationData* mSourceLocationGPU;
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
                unsigned int queryId = tracyGpuCtx_ptr->nextQueryId();
                ext->glQueryCounter(tracyGpuCtx_ptr->translateOpenGlQueryId(queryId), GL_TIMESTAMP);
                ___tracy_emit_gpu_zone_end({ uint16_t(queryId), tracyGpuCtx_ptr->getId() });
            }
#endif
            TracyCZoneEnd(mCtx);
        }

    protected:
        TracyCZoneCtx& mCtx;
    };

    void profileViewerRoot(osg::Group* root, TracyCZoneCtx& tracyCtx,
        const tracy::SourceLocationData* sourceLocationCPU, const tracy::SourceLocationData* sourceLocationGPU)
    {

        {
            osg::ref_ptr<osg::Camera> camera = new osg::Camera;
            camera->setRenderOrder(osg::Camera::PRE_RENDER, std::numeric_limits<int>::lowest());
            root->addChild(camera);
            camera->setClearMask(0);
            camera->setInitialDrawCallback(new CameraCallbackStart(tracyCtx, sourceLocationCPU, sourceLocationGPU));
        }
        {
            osg::ref_ptr<osg::Camera> camera = new osg::Camera;
            camera->setRenderOrder(osg::Camera::POST_RENDER, std::numeric_limits<int>::max());
            root->addChild(camera);
            camera->setClearMask(0);
            camera->setFinalDrawCallback(new CameraCallBackEnd(tracyCtx));
        }
    }

    void profileCamera(osg::Camera* camera, TracyCZoneCtx& tracyCtx, const tracy::SourceLocationData* sourceLocationCPU,
        const tracy::SourceLocationData* sourceLocationGPU)
    {
        camera->addPreDrawCallback(new CameraCallbackStart(tracyCtx, sourceLocationCPU, sourceLocationGPU));
        camera->addPostDrawCallback(new CameraCallBackEnd(tracyCtx));
    }

    void addGpuProfileCollector(osg::Group* root)
    {
        class CameraCollectGpu : public osg::Camera::DrawCallback
        {
            void operator()(osg::RenderInfo& renderInfo) const override
            {
                if (tracyGpuCtx_ptr)
                {
                    tracyGpuCtx_ptr->collect();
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
