package main
import "base:builtin"

absolute :: ((builtin.abs))
minimum :: ((builtin.min))
#assert(((absolute)((-7))) == 7)
#assert(((minimum)((3), (5))) == 3)
#assert(((builtin.max)((2), (5))) == 5)
main :: proc() {}
