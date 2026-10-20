package main
f :: proc($N: int = 3, v: [N]int) {
_ = v
}
main :: proc() {
buf: [3]int
f(3, buf)
}
