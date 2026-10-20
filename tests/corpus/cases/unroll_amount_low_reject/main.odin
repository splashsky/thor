package main
main :: proc() {
#unroll(0) for i in 0..<3 {
_ = i
}
}
