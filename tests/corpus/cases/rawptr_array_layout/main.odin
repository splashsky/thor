package main
main :: proc() {
#assert(size_of([3]rawptr) == 3 * size_of(uintptr))
}
