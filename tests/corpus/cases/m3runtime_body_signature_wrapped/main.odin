package p
Pointer :: (^(int))
f :: (proc "contextless" (value: (Pointer)) -> (Pointer) {return (value)})
