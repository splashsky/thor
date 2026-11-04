package p

f :: proc(n: int) {
    #unroll for i in ((n)..<(4)) {_ = i}
    #unroll((2)) for i in ((0)..=(n)) {_ = i}
}
