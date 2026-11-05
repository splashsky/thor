package p
f :: (proc "contextless" () -> (int) {return (1)})
g :: (proc "contextless" () {(((f)()) when (true) else ((f)()))})
