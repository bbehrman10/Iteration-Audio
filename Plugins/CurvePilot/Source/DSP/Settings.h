#pragma once
#include "Base.h"
#include "Product.h"
#include "Model.h"

namespace fd {
using State=std::array<float,N>;
using Specs=std::array<Param,N>;
struct Preset { std::string name; State values; };
struct Snapshot { State values{}; bool bypass=false; Meters meters; };
const Specs& spec();
const std::vector<Preset>& factory();
State initial();
int matchPreset(const State& s);
void sanitize(State& values) noexcept;
struct Controls {
    std::array<std::atomic<float>,N> fields{};
    std::atomic<bool> bypass{false};
    Controls() { store(initial()); }
    void store(const State& state) noexcept { for (int i=0;i<N;++i) fields[i]=state[i]; }
    State read() const noexcept {
        State s;
        for (int i=0;i<N;++i) s[i]=fields[i].load(std::memory_order_relaxed);
        return s;
    }
    void set(int p,float value) noexcept {
        if (p==N) bypass=value>=.5f;
        else if (p>=0 && p<N) fields[p]=spec()[p].limit(value);
    }
};
static_assert(std::atomic<float>::is_always_lock_free);
} // namespace fd

