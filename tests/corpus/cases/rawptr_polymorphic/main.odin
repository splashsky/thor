package main
main :: proc() {
f :: proc(x:$T) -> T { return x }
p:rawptr
_ = f(p)
}
