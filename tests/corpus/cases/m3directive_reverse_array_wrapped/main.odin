package p

f :: proc(values: [3]int) {
    #reverse for value, index in (values) {
        _, _ = (value), (index)
    }
    #reverse #no_bounds_check for value in (values) {
        _ = (value)
    }
}
