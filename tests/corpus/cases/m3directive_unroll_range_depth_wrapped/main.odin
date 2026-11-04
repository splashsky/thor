package p

f :: proc() {
    #unroll for i in ((0)..<(1024)) {_ = i}
    #unroll((2)) for i in ((1)..=(1024)) {_ = i}
}
