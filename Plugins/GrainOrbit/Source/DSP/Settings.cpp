#include "Settings.h"
#include "Patches.h"
namespace fd {
const Specs& spec() {
    static const auto values=makeSpecs();
    return values;
}
State initial() {
    State s;
    for (int i=0;i<N;++i) s[i]=spec()[i].initial;
    return s;
}
void sanitize(State& s) noexcept {
    for (int i=0;i<N;++i) s[i]=spec()[i].limit(s[i]);
}
const std::vector<Preset>& factory() {
    static const auto items=makePresets();
    return items;
}
int matchPreset(const State& s) {
    auto& all=factory();
    for (int k=0;k<int(all.size());++k) {
        bool same=true;
        for (int i=0;i<N;++i)
            if (std::abs(all[k].values[i]-s[i])>.000002f*std::max(1.f,spec()[i].high)) { same=false; break; }
        if (same) return k;
    }
    return -1;
}
} // namespace fd

