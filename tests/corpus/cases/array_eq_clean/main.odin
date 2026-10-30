package main
main :: proc() {
x: [3]int = {1, 2, 3}
ok := x == [3]int{1, 2, 3}
same := x == 2
_, _ = ok, same
}
