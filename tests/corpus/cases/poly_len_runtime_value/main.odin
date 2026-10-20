package main
f :: proc($N: int, v: [N]int) {
_ = v
}
main :: proc() {
n := 4
buf: [4]int
f(n, buf)
}
