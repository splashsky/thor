package main

Zero :: (rawptr)((uintptr)((0)))
One :: (rawptr)((uintptr)((1)))
Maximum :: (rawptr)(~((uintptr)((0))))
Typed :: ((^int))((uintptr)((2)))

#assert((uintptr((One)) == 1))
#assert(((Zero) < (One)))
#assert((uintptr((Maximum)) == ~((uintptr)((0)))))
#assert((uintptr((Typed)) == 2))

main :: proc() {}
