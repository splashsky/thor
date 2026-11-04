package p

foreign {
    @(thread_local="bad") bad: int
    @(thread_local) initialized: int = 1
}
