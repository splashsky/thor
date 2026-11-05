package p
Arr :: (struct(N: (int)) {data: [(N)](int)})
read :: (proc(x: (^((Arr)(($N))))) -> ([(N)](int)) {return (x.data)})
use :: (proc() {a: (Arr((2))); _ = (read)((&a))})
