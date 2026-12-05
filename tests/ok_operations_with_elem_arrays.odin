package main

main :: proc() {
    m: [2][3]int
    m[1][2] = 5
    x := m[0][1] + m[1][0]
    m[0][0] += 1
}