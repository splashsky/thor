package main
f :: proc(x: $T) -> T {
return undefined_name
}
main :: proc() {
a := f(3)
b := f(4.5)
_, _ = a, b
}

