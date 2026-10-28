package main
f :: proc() {}
main :: proc() {
 when false {} else do
f()
}
