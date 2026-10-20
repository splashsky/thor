package main
f :: proc($N: int, v: [N]int) {
_ = v
}
main :: proc() {
buf: [3]int
f(N=3, N=4, v=buf)
}
