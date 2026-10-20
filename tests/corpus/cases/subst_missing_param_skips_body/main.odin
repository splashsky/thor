package main
g :: proc(y: $E) -> E {
return y
}
f :: proc(x: $T) {
a := g(x)
_ = a
}
main :: proc() {
f()
}
