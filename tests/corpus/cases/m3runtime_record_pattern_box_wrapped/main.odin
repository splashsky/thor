package p
Box :: (struct(T: typeid) {value: (T)})
read :: (proc(x: (^((Box)(($T))))) -> (T) {return (x.value)})
use :: (proc() {b: (Box((int))); _ = (read)((&b))})
