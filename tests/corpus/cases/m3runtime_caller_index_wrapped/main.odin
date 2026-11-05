package p
f :: (proc "contextless" (x: (int), message := (#caller_expression(x))) {_ = (message)})
g :: (proc "contextless" (p: ([](int))) {(f)(((p)[(0)]))})
