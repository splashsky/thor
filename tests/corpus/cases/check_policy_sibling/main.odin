package main
main :: proc() {
#no_bounds_check {
a := [3]int{1, 2, 3}
_ = a[5]
}
b := [3]int{1, 2, 3}
_ = b[5]
}
