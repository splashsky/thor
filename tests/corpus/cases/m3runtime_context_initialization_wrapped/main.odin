package p
g :: (proc() { _ = (context) })
f :: (proc "contextless" () { (context) = (context); { _ = (context) }; (g)() })
