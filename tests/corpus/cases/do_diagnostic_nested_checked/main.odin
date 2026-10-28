package main
f :: proc() {}
main :: proc() {
 if true do #bounds_check #type_assert { a := 1; _ = a }
}
