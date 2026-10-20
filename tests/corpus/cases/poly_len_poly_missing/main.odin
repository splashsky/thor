package main
f :: proc($N: int, v: [N]$T) -> T {
return v[0]
}
main :: proc() {
x := f()
_ = x
}
