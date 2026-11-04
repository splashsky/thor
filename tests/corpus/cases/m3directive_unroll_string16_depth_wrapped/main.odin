package p

f :: proc() {
    #unroll for i in (0..<512) {
        #unroll for value in (string16(("🙂"))) {_, _ = (i), (value)}
    }
}
