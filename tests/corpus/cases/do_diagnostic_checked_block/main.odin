package main
f :: proc() {}
main :: proc() {
 if true do #bounds_check { a := 1; _ = a }
}
