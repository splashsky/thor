package main
foreign import libc "system:c"
main :: proc() { foreign a { x: int }; @(foo) a :: b; b :: libc }
