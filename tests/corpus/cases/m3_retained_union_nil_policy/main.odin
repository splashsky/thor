package main

#assert(union {^int, [^]int} != union #no_nil {^int, [^]int})
#assert(union {^int, [^]int} != union #shared_nil {^int, [^]int})
#assert(union #no_nil {^int, [^]int} == union #no_nil {^int, [^]int})
#assert(size_of(union #no_nil {^int, [^]int}) == size_of(union {^int, [^]int}))
#assert(size_of(union #shared_nil {^int, [^]int}) == size_of(union {^int, [^]int}))
E :: enum {A}
Shared :: union #shared_nil {E, ^int}

main :: proc() {}
