package main

#assert(struct{x: int `tag`} == struct{x: int "t\x61g"})
#assert(struct{x: int `tag`} != struct{x: int `other`})
#assert(struct{x: int ""} == struct{x: int})
#assert(struct{x, y: int `tag`} == struct{x: int `tag`, y: int `tag`})
#assert(#soa[3]struct{x: int `tag`} == #soa[3]struct{x: int "tag"})

main :: proc() {}
