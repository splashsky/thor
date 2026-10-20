package main
f :: proc($N: int, v: [$N]int) -> int {
_ = v
return N
}
main :: proc() {
buf: [3]int
x := f(3, buf)
_ = x
}
