package p
f :: proc(values: map[int]int) {
    #reverse #no_bounds_check for key, value in (values) {_, _ = key, value}
}
