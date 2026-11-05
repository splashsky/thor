package p
P :: (distinct (proc "contextless" ()))
Inner :: (struct {f: (P), x: (int)})
Outer :: (struct {inner: (Inner)})
work :: (proc "contextless" () {})
f :: (proc "contextless" (p: (^(Outer))) {((p).inner.f) = (work); ((p).inner.x) = (1)})
