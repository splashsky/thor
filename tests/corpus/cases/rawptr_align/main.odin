package main
main :: proc() {
#assert(align_of(rawptr) == align_of(uintptr))
}
