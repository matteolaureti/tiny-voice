#pragma once
#include <algorithm>
#include <cmath>
#include <cstddef>

// A fixed 200 ms of context, taken from the mic when speech may still
// be present. Measure in 20 ms frames, independent of callback boundaries.
struct Endpoint {
    static constexpr int tail = 3200;
    float recent[100] = {};
    float sum = 0;
    size_t count = 0, frames = 0;
    void push(const float *pcm, size_t n) {
        for (size_t i = 0; i < n; ++i) {
            sum += pcm[i] * pcm[i];
            if (++count == 320) {
                recent[frames++ % 100] = sum / 320;
                count = 0;
                sum = 0;
            }
        }
    }
    bool quiet() const {
        if (frames < 50)
            return false;
        float peak = *std::max_element(recent, recent + 100);
        float limit = std::min(0.00020f, peak * 0.10f);
        if (peak < 0.00010f)
            return false;
        if (count > 32 && sum / count > limit)
            return false;
        for (int i = 1; i <= 5; i++)
            if (recent[(frames - i) % 100] > limit)
                return false;
        return true;
    }
};
