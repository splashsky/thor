package main
f :: proc($N: int, v: [N]int) {
_ = v[0]
}
main :: proc() {
buf: [3]int
f(3, buf)
}

