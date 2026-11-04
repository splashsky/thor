package p

f :: proc() {
    #unroll for i in ((0)..<(2)) {
        #unroll for j in ((0)..<(511)) {_, _ = (i), (j)}
        #unroll for j in ((0)..<(3)) {_, _ = (i), (j)}
    }
    #unroll for k in ((0)..<(1023)) {_ = (k)}
}
