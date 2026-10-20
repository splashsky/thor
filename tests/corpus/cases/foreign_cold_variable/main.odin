package main
foreign import libc "system:c"
foreign libc {
@(cold) bar : i32
}
main :: proc() {
_ = bar
}
