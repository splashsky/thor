package p
E :: enum {a, b}
f :: proc() {
    #reverse #no_bounds_check for value in (E) {_ = value}
}
