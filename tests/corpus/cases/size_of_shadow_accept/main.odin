package main
size_of :: proc(x: int) -> int {
return x
}
main :: proc() {
x := size_of(1)
_ = x
}
