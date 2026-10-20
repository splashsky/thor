package main
f :: proc($N: int, v: [N]int) {
_ = v
}
main :: proc() {
buf: [0]int
f(0, buf)
}
