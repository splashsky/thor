package p
@(require_results) f :: (proc "contextless" () -> (int) {return (1)})
g :: (proc "contextless" () {((f)())})
