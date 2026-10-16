package main
import "core:fmt"
events:int
items::proc()->[3]int{events+=1;return {2,4,6}}
main::proc(){sum:=0;#unroll for x in items() {sum+=x};fmt.println(sum,events)}
