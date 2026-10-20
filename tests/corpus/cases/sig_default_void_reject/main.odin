package main
g :: proc() {}
f :: proc(x: int = g()) -> int {
return x
}
main :: proc() {
_ = f()
}
