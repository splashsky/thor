package main

Queue :: (struct($T: typeid) { data: ([dynamic](T)) })
push :: proc(q: (^(($Q/Queue($T)))), value: (T)) {}
alias :: ((push))
other :: ((alias))
main :: proc() {}
