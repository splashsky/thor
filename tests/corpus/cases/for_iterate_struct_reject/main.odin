package main
S :: struct {x: int, y: int}
main :: proc() {
s := S{1, 2}
for v in s {
_ = v
}
}
