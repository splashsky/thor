package main
main :: proc() {
#unroll(2.5) for i in 0..<4 {
_ = i
}
}
