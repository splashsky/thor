package p
Box :: (struct(T: typeid, N: (int)) {value: (T)})
f :: (proc(x: (^Box(($T)))) {})
