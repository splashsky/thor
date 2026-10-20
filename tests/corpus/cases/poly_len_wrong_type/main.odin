package main
f :: proc($N: int, v: [N]int) {
_ = v
}
main :: proc() {
buf: [3]int
f("x", buf)
}
