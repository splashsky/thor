package main
f :: proc(x: int = nil) -> int {
return x
}
main :: proc() {
_ = f()
}
