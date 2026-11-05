package main

Link :: (^(Node))
Node :: (struct { next: (Link) })
Links :: ([2]^(List))
List :: (struct { next: (Links) })

#assert((size_of((Link)) == size_of((rawptr))))
#assert((size_of((Links)) == 2 * size_of((rawptr))))
#assert((offset_of((Node), next) == 0))
#assert((offset_of((List), next) == 0))

accept :: proc(p: (Link)) -> ^(Node) { return (p) }
main :: proc() {}
