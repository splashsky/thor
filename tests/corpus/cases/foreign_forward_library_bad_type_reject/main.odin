package main
foreign libc { x: Missing }
foreign import libc "system:c"
main :: proc() { _ = x }
