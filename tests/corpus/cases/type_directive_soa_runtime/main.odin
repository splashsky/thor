package main
import "core:fmt"
S::struct{x,y:int}
events:int
touch::proc(n:int)->int{events=events*10+n;return n}
main::proc(){a:=#soa [2]S{{touch(1),touch(2)},{touch(3),touch(4)}};fmt.println(a[0].x,a[1].y,events)}
