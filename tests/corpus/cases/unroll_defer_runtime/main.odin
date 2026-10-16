package main
import "core:fmt"
events:int
main::proc(){#unroll for i in 1..=3 {defer events=events*10+i};fmt.println(events)}
