package main
foreign import libc "system:c"
main :: proc() { a :: libc; { a := 1; _ = a }; _ = a }
