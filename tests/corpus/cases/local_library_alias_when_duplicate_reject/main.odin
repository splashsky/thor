package main
foreign import libc "system:c"
main :: proc() { a :: libc; when true { a :: 1 }; _ = a }
