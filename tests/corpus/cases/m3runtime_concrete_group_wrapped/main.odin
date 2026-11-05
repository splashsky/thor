package p

Status :: (enum (u8) {Ok})
p :: (proc(ptr: (rawptr), a := (context.allocator), loc := (#caller_location)) -> (Status) {for {}})
g :: (proc{p})
