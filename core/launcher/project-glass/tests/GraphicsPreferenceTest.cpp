// SPDX-License-Identifier: GPL-3.0-only
// The text of Windows' graphics entries: only GpuPreference may change.
#include "../GraphicsPreference.h"
#include <cassert>
#include <cstdio>
using namespace GraphicsPreference;
int main()
{
    assert(in(QString()).isEmpty() && in("AutoHDREnable=2097;").isEmpty());
    assert(in("GpuPreference=2;") == "2" && in("AutoHDREnable=48;GpuPreference=1;") == "1" && in("SwapEffectUpgradeEnable=0; gpupreference=0") == "0");
    assert(with(QString(), "2") == "GpuPreference=2;");
    assert(with("AutoHDREnable=2097;", "2") == "AutoHDREnable=2097;GpuPreference=2;");
    assert(with("GpuPreference=1;AppStatus=1;", "2") == "AppStatus=1;GpuPreference=2;");
    assert(with("GpuPreference=2;", QString()).isEmpty());
    // On and off again gives back what was there.
    for (const QString before : { "", "AutoHDREnable=2097;", "AppStatus=1;AutoHDREnable=2097;", "AutoHDREnable=48;GpuPreference=1;", "GpuPreference=0;" })
        assert(with(with(before, "2"), in(before)) == before);
    std::puts("ok");
}
