package p
f :: proc() {
    #reverse #no_bounds_check for i in (0..<3) {_ = i}
}
