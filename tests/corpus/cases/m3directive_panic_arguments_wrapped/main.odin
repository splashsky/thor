package p

f :: proc(s: string) {
    #panic()
    #panic((3), 5)
    #panic((7))
    #panic((s))
}
