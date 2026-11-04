package p

f :: proc() {
    _ = type_info_of((int))
    _ = typeid_of(([3]int))
    _ = type_info_of((typeid_of((int))))
}
