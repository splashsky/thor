package p

f :: proc() {
    #unroll for i in ((1)..<(4)) {_ = (i)}
    #unroll((2)) for v, index in ((-2)..=(2)) {_, _ = (v), (index)}
    #unroll for in (0..<4) {}
    #unroll for _ in ((2)..<(3)) do _ = (1)
}
