package main
P :: struct {
a: int
}
f :: proc(s: $T) {
_ = s.a
}
main :: proc() {
p: P
f(p)
}
