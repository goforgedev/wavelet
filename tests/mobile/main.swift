import WaveletCore

let positive = wavelet_apply(13, 3)
precondition(positive.status == 0 && positive.value == 42)
let negative = wavelet_apply(-7, 2)
precondition(negative.status == 0 && negative.value == -9)
let denied = wavelet_apply(1, -1)
precondition(denied.status == 1 && denied.value == 0)
let overflow = wavelet_apply(Int64.max, 0)
precondition(overflow.status == 3 && overflow.value == 0)
// Trap recovery must allow subsequent calls from the same Swift thread.
for i in Int64(-100)...100 {
    let result = wavelet_apply(i, 7)
    precondition(result.status == 0)
    precondition(result.value == (i < 0 ? i - 7 : 3 * i + 7))
}
print("Wavelet Swift score passed")
