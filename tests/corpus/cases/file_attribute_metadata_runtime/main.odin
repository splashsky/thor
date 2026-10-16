package main
import "core:fmt"
events:int
touch::proc "contextless" (n:int)->int{events=events*10+n;return n}
@(custom=touch(9)) a:int=touch(1)
main::proc(){fmt.println(a,events)}
