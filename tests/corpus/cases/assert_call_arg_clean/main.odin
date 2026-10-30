package main
U :: union{int, string}
take :: proc(x: int) {}
main :: proc() {
u: U = 7
take(u.(int))
}
