package main

import "core:fmt"

main :: proc() {
    i: int = 123
    f: f64 = cast(
        f64)i
    u: u32 = cast(u32)f

    fmt.println(f) // 123
    fmt.println(u) // 123
}