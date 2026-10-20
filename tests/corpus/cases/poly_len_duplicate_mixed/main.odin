package main
f :: proc($N: int, v: [N]int) {
_ = v
}
main :: proc() {
buf: [3]int
f(3, v=buf, N=4)
}
