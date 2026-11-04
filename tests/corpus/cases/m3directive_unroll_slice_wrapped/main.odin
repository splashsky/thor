package p

f :: proc(values: []int) {
    #unroll((2)) for value, index in ((values)) {_, _ = (value), (index)}
}
