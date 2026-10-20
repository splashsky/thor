package main
main :: proc() {
a := [3]int{1, 2, 3}
#no_bounds_check _ = a[5]
}
