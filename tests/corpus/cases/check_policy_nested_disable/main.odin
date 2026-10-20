package main
main :: proc() {
#bounds_check {
a := [3]int{1, 2, 3}
#no_bounds_check {
_ = a[5]
}
}
}
