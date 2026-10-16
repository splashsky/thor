package main
import "core:fmt"
events:int
touch::proc "contextless" (n:int)->int{events=events*10+n;return n}
@(private="file") a:int=touch(1)
@() b:int=touch(2)
@() helper::proc()->int{return a+b}
main::proc(){fmt.println(helper(),events)}
