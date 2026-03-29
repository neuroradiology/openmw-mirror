#include <benchmark/benchmark.h>

#include <apps/openmw/mwlua/localscripts.hpp>
#include <apps/openmw/mwlua/object.hpp>

namespace
{
    [[gnu::noinline]] bool dynamicCastSelfObj(const MWLua::Object& object)
    {
        return dynamic_cast<const MWLua::SelfObject*>(&object);
    }

    [[gnu::noinline]] bool virtualFuncSelfObj(const MWLua::Object& object)
    {
        return object.isSelfObject();
    }

    void bmDynamicCast(benchmark::State& state)
    {
        MWLua::GObject object(ESM::FormId{});
        for ([[maybe_unused]] auto _ : state)
        {
            benchmark::DoNotOptimize(dynamicCastSelfObj(object));
        }
    }

    void bmDynamicCastEq(benchmark::State& state)
    {
        MWLua::SelfObject object(MWLua::LObject{ ESM::FormId{} });
        for ([[maybe_unused]] auto _ : state)
        {
            benchmark::DoNotOptimize(dynamicCastSelfObj(object));
        }
    }

    void bmVirtualFunction(benchmark::State& state)
    {
        MWLua::GObject object(ESM::FormId{});
        for ([[maybe_unused]] auto _ : state)
        {
            benchmark::DoNotOptimize(virtualFuncSelfObj(object));
        }
    }

    void bmVirtualFunctionEq(benchmark::State& state)
    {
        MWLua::SelfObject object(MWLua::LObject{ ESM::FormId{} });
        for ([[maybe_unused]] auto _ : state)
        {
            benchmark::DoNotOptimize(virtualFuncSelfObj(object));
        }
    }
}

BENCHMARK(bmDynamicCast);
BENCHMARK(bmDynamicCastEq);
BENCHMARK(bmVirtualFunction);
BENCHMARK(bmVirtualFunctionEq);

BENCHMARK_MAIN();
