package p

f :: proc() {
    _ = type_info_of(int)
    _ = typeid_of(int)
    _ = type_info_of(typeid_of(int))
}
