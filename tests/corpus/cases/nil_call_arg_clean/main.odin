package main
p :: proc(x: ^int) -> int {
return 1
}
main :: proc() {
y := p(nil)
_ = y
}
