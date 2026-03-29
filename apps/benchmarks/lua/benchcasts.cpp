#include <benchmark/benchmark.h>

#include <apps/openmw/mwlua/localscripts.hpp>
#include <apps/openmw/mwlua/object.hpp>

namespace
{
    void bmDynamicCast(benchmark::State& state)
    {
        MWLua::GObject object({});
        for ([[maybe_unused]] auto _ : state)
        {
            benchmark::DoNotOptimize(dynamic_cast<const MWLua::SelfObject*>(&object));
        }
    }

    void bmDynamicCastEq(benchmark::State& state)
    {
        MWLua::SelfObject object({});
        for ([[maybe_unused]] auto _ : state)
        {
            benchmark::DoNotOptimize(dynamic_cast<const MWLua::SelfObject*>(&object));
        }
    }

    void bmVirtualFunction(benchmark::State& state)
    {
        MWLua::GObject object({});
        for ([[maybe_unused]] auto _ : state)
        {
            benchmark::DoNotOptimize(object.isSelfObject());
        }
    }

    void bmVirtualFunctionEq(benchmark::State& state)
    {
        MWLua::SelfObject object({});
        for ([[maybe_unused]] auto _ : state)
        {
            benchmark::DoNotOptimize(object.isSelfObject());
        }
    }
}

BENCHMARK(bmDynamicCast);
BENCHMARK(bmDynamicCastEq);
BENCHMARK(bmVirtualFunction);
BENCHMARK(bmVirtualFunctionEq);

BENCHMARK_MAIN();
