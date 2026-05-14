enum SuiteErr : Error {
    BadInput,
}

static i32! double_pos(i32 n) {
    guard (n > 0) else {
        fail SuiteErr.BadInput
    }
    return n * 2
}

static i32 run_defer(i32 *acc) {
    defer *acc += 100
    defer {
        *acc = *acc * 2
    }
    return *acc + 1
}

test "embed loads png magic bytes" {
    const u8[] logo = embed("../../assets/neoc_logo.png")
    assert(logo.len > 8)
    assert(logo[0] == 0x89 && logo[1] == 0x50)
    assert(logo[2] == 0x4E && logo[3] == 0x47)
}

test "guard and errors work" {
    const i32 ok = double_pos(6)
    assert(ok == 12)
    const i32 fb = double_pos(0) catch -1
    assert(fb == -1)
    const i32 tag = double_pos(-3) catch (Error err) switch (err) {
        SuiteErr.BadInput => 42,
        default => 0,
    }
    assert(tag == 42)
}

test "defer runs lifo after return eval" {
    i32 acc = 3
    const i32 ret = run_defer(&acc)
    assert(ret == 4)
    assert(acc == 106)
}

test "switch expression matches ranges" {
    const i32 score = 87
    const i32 grade = switch (score) {
        90...100 => 4,
        80..<90 => 3,
        70..<80 => 2,
        default => 1,
    }
    assert(grade == 3)
}
