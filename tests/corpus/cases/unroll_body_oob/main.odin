package main
main :: proc() {
a := [3]int{1, 2, 3}
#unroll for i in 0..<3 {
_ = a[5]
}
}
