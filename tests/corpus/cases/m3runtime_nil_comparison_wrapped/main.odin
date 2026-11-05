package p
E :: (enum {A, B})
f :: (proc "contextless" (value: (^(int))) -> (bool) { return ((value) == (nil)) })
g :: (proc "contextless" (value: ([](int))) -> (bool) { return ((nil) != (value)) })
h :: (proc "contextless" (value: (E)) -> (bool) { return ((value) == (nil)) })
