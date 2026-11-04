package test
main :: proc() {
    varxx := true
    intxx :: 1
    #assert(varxx)
    #assert(intxx, varxx)
    #assert((intxx), varxx)
    #assert(true, varxx)
    #assert(false, (varxx))
    #assert(true, 12)
}
