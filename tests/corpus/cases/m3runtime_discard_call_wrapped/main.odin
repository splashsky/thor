package p
f :: (proc "contextless" () -> (int) {return (1)})
g :: (proc "contextless" () {(f)(); ((f)())})
