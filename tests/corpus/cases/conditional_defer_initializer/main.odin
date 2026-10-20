package main
f :: proc() {
}
main :: proc() {
if defer f() {
}
}
