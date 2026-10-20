package main
f :: proc(x: int = "s") -> int {
return x
}
main :: proc() {
_ = f()
}
