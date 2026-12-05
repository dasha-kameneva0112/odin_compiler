package main

f :: proc() {}

main :: proc() {
    for i := 0;
        i < 3;
        i += 1 do f()
}