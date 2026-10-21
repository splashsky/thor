package main
f :: proc() -> (int, bool) {
return 1, false
}
main :: proc() {
f() or_else unreachable()
}
