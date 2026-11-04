package p

foreign {
    value: int
    callback: proc()
}

#assert(type_of(callback) == proc "c" ())
