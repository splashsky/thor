package p

f :: proc() {
    x := 1
    #panic((size_of(&x)), 2)
}
