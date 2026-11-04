package p

f :: proc() {
    #unroll for i in (0..<512) {
        #unroll for value in (("é")) {_, _ = (i), (value)}
    }
}
