#include "WaveletCore.h"
#include <setjmp.h>
#include <stdlib.h>

extern int64_t wavelet_apply_impl(int64_t, int64_t);

// Recover within the C boundary, without unwinding Swift frames. Only pure
// scalar functions are admitted. No resource destructors or callbacks.
static _Thread_local jmp_buf *active;
static _Thread_local int32_t fault;

_Noreturn void wvl_fail(int64_t n) {
    if (!active) abort();
    fault = n == 0 ? -1 : (int32_t)n;
    longjmp(*active, 1);
}

WaveletResult wavelet_apply(int64_t x, int64_t y) {
    jmp_buf frame;
    jmp_buf *previous = active;
    active = &frame;
    if (setjmp(frame) == 0) {
        int64_t value = wavelet_apply_impl(x, y);
        active = previous;
        return (WaveletResult){value, 0};
    }
    active = previous;
    return (WaveletResult){0, fault};
}

// NativeLink scalar support, with the library fault path above.
int64_t wvl_div(int64_t a, int64_t b) {
    if (!b || (a == INT64_MIN && b == -1)) wvl_fail(3);
    return a / b;
}

int64_t wvl_rem(int64_t a, int64_t b) {
    if (!b) wvl_fail(3);
    return b == -1 ? 0 : a % b;
}

int64_t wvl_char(int64_t n) {
    if (n < 0 || n > 1114111 || (n >= 55296 && n <= 57343)) wvl_fail(4);
    return n;
}
