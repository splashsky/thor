package main
Queue :: (struct($T: typeid) { data: (T) })
one :: proc(q: (^(($Q/Queue($T)))), value: (T)) {}
many :: proc(q: (^(($Q/Queue($T)))), values: ..(T)) {}
push :: proc{one, many}
main :: proc() {}
