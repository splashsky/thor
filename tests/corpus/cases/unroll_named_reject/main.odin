package main
main :: proc() {
#unroll(n = 2) for i in 0..<4 {
_ = i
}
}
