package main
f :: proc(v: [N]int, $N: int) {
_ = v
}
main :: proc() {
buf: [3]int
f(buf, 3)
}
