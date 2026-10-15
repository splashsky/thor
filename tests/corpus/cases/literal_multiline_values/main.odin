package main
import "core:fmt"
Text :: """
  a
  b
  """
Raw :: ```
  a\n
  ```
main :: proc() { fmt.println(Text == "a\nb", Raw == "a\\n") }
