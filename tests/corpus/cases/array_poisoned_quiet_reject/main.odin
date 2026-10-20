package main
main :: proc() {
a := [3]int{1, nosuch, 3}
x := a[0]
_ = x
}
