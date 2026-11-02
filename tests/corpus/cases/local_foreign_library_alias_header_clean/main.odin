package main
foreign import libc "system:c"
main :: proc() { a :: libc; foreign a { x: int }; _ = x }
