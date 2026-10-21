package main
f :: proc() -> (int, bool) {
return 1, false
}
main :: proc() {
x := f() or_else panic(1)
_ = x
}
