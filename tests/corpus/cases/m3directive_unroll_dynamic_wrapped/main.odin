package p

f :: proc(values: [dynamic]int, fixed: [dynamic;4]int) {
    #unroll((2)) for value, index in ((values)) {_, _ = (value), (index)}
    #unroll((3)) for value in (fixed) {_ = (value)}
}
