package main
import "core:fmt"
A::[0]int{}
main::proc(){events:=0;#unroll for x in A {events+=x+1};fmt.println(events)}
