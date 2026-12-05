package main

f :: proc() {}

main :: proc() {
    x := 1
    switch 
    x {
    case 
    1:
        f()
    case 2:
        f()
    }
}