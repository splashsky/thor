package main
foreign import "system:absent_alpha.lib"
foreign import "missing_dir/absent_beta.lib"
foreign import "system:absent_\x67amma.lib"
foreign absent_alpha { a :: proc "contextless" () --- }
foreign absent_beta { b :: proc "contextless" () --- }
foreign absent_gamma { c :: proc "contextless" () --- }
main :: proc() {}
