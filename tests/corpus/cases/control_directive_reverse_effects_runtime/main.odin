package main
import "core:fmt"
events:int
items::proc()->[3]int{events=events*10+1;return {2,4,6}}
main::proc(){sum:=0;#reverse for x in items() {defer events=events*10+x;sum+=x};fmt.println(sum,events)}
