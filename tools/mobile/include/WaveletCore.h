#ifndef WAVELET_CORE_H
#define WAVELET_CORE_H
#include <stdint.h>

// Status zero carries a result. A failure carries its Wavelet trap number.
typedef struct {
    int64_t value;
    int32_t status;
} WaveletResult;
WaveletResult wavelet_apply(int64_t x, int64_t y);
#endif
