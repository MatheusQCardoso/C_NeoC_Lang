#!/usr/bin/env neoc

i32 main(const str[] args) {
    const i32 answer = 42
    println("answer=${answer}, argc=${args.len}")
    return 0
}
