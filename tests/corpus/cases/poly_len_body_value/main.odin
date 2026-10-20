package main
f :: proc($N: int, v: [N]int) -> int {
x := N + 1
_ = v
return x
}
main :: proc() {
buf: [3]int
x := f(3, buf)
_ = x
}
