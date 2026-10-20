package main
f :: proc($N: int, v: [N]$T) -> T {
return v[0]
}
main :: proc() {
buf: [3]int
x := f(4, buf)
_ = x
}
