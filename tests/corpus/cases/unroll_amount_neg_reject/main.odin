package main
main :: proc() {
#unroll(-1) for i in 0..<3 {
_ = i
}
}
