package main
main :: proc() {
    outer: for {
        for {
            (1 == 1) or_break outer
            ((1 == 1) or_continue outer)
        }
    }
}
