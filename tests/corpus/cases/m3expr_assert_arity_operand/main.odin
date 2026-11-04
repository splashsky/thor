package test
main :: proc() {
    x := 1
    #assert(size_of(&x), true, true)
    #assert((size_of(&x)), true, true)
    #assert(missing, true, true)
    #assert((missing), true, true)
}
