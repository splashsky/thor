package p
E :: enum {a, b}
f :: proc() {
    #reverse for value in E {_ = value}
}
