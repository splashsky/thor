package main
p :: proc(x: ^int) -> int {
return 1
}
main :: proc() {
y: int = p
_ = y
}
