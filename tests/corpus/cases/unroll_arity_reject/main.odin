package main
main :: proc() {
#unroll(2, 3) for i in 0..<4 {
_ = i
}
}
