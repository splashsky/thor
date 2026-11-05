package main

factory :: proc($E: (typeid)) -> (proc((E), (E)) -> (bool)) {for {}}
consumer :: proc($E: (typeid), callback: (proc((E)) -> (E))) {}
main :: proc() {}
