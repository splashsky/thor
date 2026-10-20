package main
f :: proc(a: $T, b: $E) -> T {
return a + b
}
main :: proc() {
r := f(1, 2)
_ = r
}
