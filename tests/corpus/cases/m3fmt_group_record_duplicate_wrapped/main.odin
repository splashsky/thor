package main
Queue :: (struct($T: typeid) { data: (T) })
one :: proc(q: ^((Queue)((int))), value: ([]($T))) {}
many :: proc(q: ^((Queue)((int))), values: ..($T)) {}
push :: proc{one, many}
main :: proc() {}
