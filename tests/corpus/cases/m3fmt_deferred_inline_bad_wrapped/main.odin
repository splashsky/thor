package main
finish :: (#force_inline (proc "contextless" (n: (string)) {}))
@(deferred_in=(finish)) start :: (proc "contextless" (n: (int)) -> (bool) { return (true) })
main :: proc() {}
