T nc_min<T>(T a, T b) => (a < b) ? a : b

T square<T>(T x) => x * x

T unused_generic<T>(T x) => x + x

struct Pair<A, B> {
    A first
    B second
}

comptime str friendly_type_name<T>() => comptime switch (T) {
    i32     => "int32",
    i64     => "int64",
    f64     => "float64",
    default => typeinfo(T).name,
}

i32 main(void) {
    assert(nc_min(10, 20) == 10)
    assert(nc_min(30, 5) == 5)
    assert(square<i32>(6) == 36)
    assert(square<f64>(2.5) == 6.25)

    Pair<i32, f64> p = { .first = 42, .second = 1.5 }
    assert(p.first == 42 && p.second == 1.5)

    const i32 value = 12
    const str tn = friendly_type_name<typeof(value)>()
    assert(tn == "int32")

    const str tn_u64 = friendly_type_name<u64>()
    assert(tn_u64 == "u64")

    const str field_name = nameof(value)
    assert(field_name == "value")

    const usize sz = typeinfo(u64).size
    const usize al = typeinfo(u64).align
    assert(sz == 8)
    assert(al >= 4)

    println("generics_comptime: OK")
    return 0
}
