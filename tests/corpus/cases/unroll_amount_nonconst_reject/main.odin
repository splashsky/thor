package main
main :: proc() {
n := 2
#unroll(n) for i in 0..<4 {
_ = i
}
}
