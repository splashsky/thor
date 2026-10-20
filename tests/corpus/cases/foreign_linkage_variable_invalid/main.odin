package main
foreign import libc "system:c"
foreign libc {
@(linkage="bogus") bar : i32
}
main :: proc() {
_ = bar
}
