package main

@(private, thread_local = ("localexec")) value: (int)
main :: proc() { (value) += 1 }
