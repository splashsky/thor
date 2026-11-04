package p

Flag :: !ODIN_BEDROCK
when Flag { First :: 1 }
when (Flag) { Second :: 2 }
#assert(First == 1 && Second == 2)
