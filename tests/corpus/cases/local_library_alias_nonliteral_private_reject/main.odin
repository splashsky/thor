package main
foreign import libc "system:c"
main :: proc() { @(private = missing) a :: libc; _ = a }
