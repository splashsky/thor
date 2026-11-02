package main
foreign import libc "system:c"
main :: proc() { libc := 1; _ = libc }
