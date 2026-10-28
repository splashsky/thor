package main
f :: proc() -> (int, int) { return 1, 2 }
main :: proc() {
 x := -f()
 _ = x
}
