package main
D :: distinct string
f :: proc(d: D) {
for c in d {
_ = c
}
}
main :: proc() {
f("hi")
}
