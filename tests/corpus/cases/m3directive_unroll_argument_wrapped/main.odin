package p

f :: proc(n: int) {
    #unroll((0)) for i in 0..<4 {_ = i}
    #unroll((-2)) for i in 0..<4 {_ = i}
    #unroll((1+1024)) for i in 0..<4 {_ = i}
    #unroll((false)) for i in 0..<4 {_ = i}
    #unroll((n)) for i in 0..<4 {_ = i}
    #unroll(count=(0), (3)) for i in 0..<4 {_ = i}
}
