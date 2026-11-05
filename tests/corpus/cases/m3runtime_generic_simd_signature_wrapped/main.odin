package p
@(private="file") Vec :: (#simd[4](u32))
f :: (proc "contextless" (value: (Vec), $N: (int)) -> (Vec) {return (value)})
