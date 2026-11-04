package p

f :: proc() {
    a: [3]int
    #no_bounds_check {#bounds_check _ = (a)[(3)]}
}
