package main
main :: proc() {
x := 1
p := cast(^int)x
_, _ = p, x
}
