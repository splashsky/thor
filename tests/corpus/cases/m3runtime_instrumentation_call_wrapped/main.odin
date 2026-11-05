package p
@(no_instrumentation=(false)) f :: (proc "contextless" () -> (int) {return (1)})
value := (f)()
