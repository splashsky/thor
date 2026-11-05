package dep
first :: (proc(x: int) -> int {return x})
second :: (proc(x: f64) -> f64 {return x})
group :: (proc{first, second})
again :: (group)
