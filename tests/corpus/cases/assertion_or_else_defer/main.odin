package main
f :: proc() -> (int, bool) {
return 1, false
}
main :: proc() {
defer f() or_else panic("e")
}
