package p

f :: proc() {
    a: [3]int
    #no_bounds_check _ = (a)[(3)]
    #no_bounds_check _ = (a)[(3):(1)]
    #bounds_check {#no_bounds_check _ = (a)[(4)]}
    #type_assert {_ = (1)}
}
