package main
import "core:fmt"
events:int
touch::proc "contextless" (n:int)->int{events=events*10+n;return n}
@() unused:int=touch(9)
main::proc(){fmt.println(events)}
