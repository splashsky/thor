package main
main :: proc() {
    outer: switch {case: (1 == 1) or_continue outer}
    loop: for {defer (1 == 1) or_break loop}
}
