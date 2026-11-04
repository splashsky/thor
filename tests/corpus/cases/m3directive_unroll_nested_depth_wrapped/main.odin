package p

f :: proc() {
    #unroll for i in ((0)..<(2)) {
        #unroll for j in ((0)..<(512)) {_, _ = (i), (j)}
    }
}
