package p
stop :: (proc "contextless" () -> ! {for {}})
f :: (proc "contextless" () -> ! {(stop)()})
