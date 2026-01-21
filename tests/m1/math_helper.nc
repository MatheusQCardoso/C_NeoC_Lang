static i32 helper_secret() => 100

i32 add_pair(i32 a, i32 b) {
    return a + b + helper_secret()
}
