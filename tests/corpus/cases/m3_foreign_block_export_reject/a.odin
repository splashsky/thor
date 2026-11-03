package main
foreign import libc "system:c"
foreign libc { @(export) ext :: proc(x: int) --- }
