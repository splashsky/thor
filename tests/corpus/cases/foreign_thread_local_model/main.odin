package main
foreign import libc "system:c"
foreign libc {
@(thread_local="x") bar : i32
}
main :: proc() {
_ = bar
}
