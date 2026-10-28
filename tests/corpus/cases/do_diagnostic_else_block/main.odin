package main
f :: proc() {}
main :: proc() {
 if false {} else do { a := 1; _ = a }
}
