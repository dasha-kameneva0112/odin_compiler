package main

Pair :: struct { a: int }

main :: proc() {
    x := Pair{a = 1}
    if x == (Pair{a = 1}) {   }
}