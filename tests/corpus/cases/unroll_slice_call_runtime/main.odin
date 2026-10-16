package main
import "core:fmt"
events:int
A:[3]int={2,4,6}
items::proc()->[]int{events+=1;return A[:]}
main::proc(){sum:=0;#unroll(2) for x in items() {sum+=x};fmt.println(sum,events)}
