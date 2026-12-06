package main

f :: proc(a: int, b: int) -> int { return a }

main :: proc() {
    z := (f(1,
        2) + 3)
}