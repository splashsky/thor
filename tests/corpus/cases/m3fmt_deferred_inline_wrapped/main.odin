package main
finish :: (#force_inline (proc "contextless" (n: (int)) {}))
@(deferred_in=(finish)) start :: (proc "contextless" (n: (int)) -> (bool) { return (true) })
main :: proc() {}
