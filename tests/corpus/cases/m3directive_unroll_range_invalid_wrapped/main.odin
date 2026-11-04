package p

f :: proc() {
    #unroll for i in (2..<1) {_ = i}
    #unroll((2)) for i in ((1)..<(1)) {_ = i}
}
