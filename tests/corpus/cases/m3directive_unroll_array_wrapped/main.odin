package p

f :: proc(values: [3]int, empty: [0]int) {
    #unroll for value, index in ((values)) {_, _ = (value), (index)}
    #unroll((2)) for value in (values) {_ = (value)}
    #unroll((1)) for value in (empty) {_ = (value)}
    #unroll for i in (0..<2) {
        #unroll((3)) for value, index in (values) {_, _, _ = (i), (value), (index)}
    }
}
