package p

f :: proc(values: [3]int) {
    #unroll((1024)) for value in (values) {_ = (value)}
}
