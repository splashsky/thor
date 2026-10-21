package main
f :: proc() -> (int, bool) {
return 1, false
}
main :: proc() {
x := f() or_else unreachable()
_ = x
}
