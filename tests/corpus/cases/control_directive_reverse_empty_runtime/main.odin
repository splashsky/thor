package main
import "core:fmt"
main::proc(){a:[0]int;events:=0;#reverse for x in a {events+=x+1};fmt.println(events)}
