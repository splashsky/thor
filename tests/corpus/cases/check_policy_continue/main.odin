package main
main :: proc() {
#no_bounds_check {
_ = 1
}
nosuchfn()
}
