package main

f :: proc(a: [2]int, b: int) {}

main :: proc() {
  f({1, 2}, 3)
}