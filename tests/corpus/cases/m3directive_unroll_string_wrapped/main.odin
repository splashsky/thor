package p

f :: proc() {
    #unroll for value, index in (("aé")) {_, _ = (value), (index)}
}
