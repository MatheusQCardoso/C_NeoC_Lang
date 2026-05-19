/* Positive tests for owned SBO String and standalone interpolation */

struct Person {
    str first
    str last
    i32 age
}

String Person.full_name() => "${self.first} ${self.last}"
bool Person.is_adult() => self.age >= 18

static usize take_borrowed(const str s) => s.len

static String make_moved(const str a, const str b) {
    String out = "${a}-${b}"
    return out
}

static String! maybe_label(bool ok, const str name) {
    if (!ok) fail EmptyError
    return "ok:${name}"
}

i32 main(void) {
    /* User's exact Person example */
    Person p = { "John", "Doe", 35 }
    println("${p.full_name()} is an adult? ${p.is_adult()}")
    assert(p.full_name() == "John Doe")
    assert("John Doe" == p.full_name())
    assert(p.full_name() != "Jane Doe")

    if (p.full_name() == "John Doe") {
        assert(take_borrowed(p.full_name()) == 8)
    } else {
        assert(false)
    }

    /* const String auto-drop + nested interpolation */
    const String nested = "name=${p.full_name()}!"
    assert(nested == "name=John Doe!")
    assert(nested.len == 14)
    assert(nested[0] == 'n')
    assert(strlen(nested.cstr()) == 14)
    assert(strcmp(nested.cstr(), "name=John Doe!") == 0)

    /* SBO (< 32 bytes) -> deep clone -> heap growth (> 64 bytes) */
    String a = "hi"
    String b = a
    b.push_str(", ")
    b.push_str(p.full_name())
    b.push_char('!')
    assert(a == "hi")
    assert(b == "hi, John Doe!")

    String long_s = "${b} ${b} ${b} ${b} ${b} ${b}"
    assert(long_s.len == b.len * 6 + 5)
    assert(strlen(long_s.cstr()) == long_s.len)
    assert(take_borrowed(long_s.as_str()) == long_s.len)

    /* Self-push and self-assignment safety */
    String dup = "ab"
    dup.push_str(dup)
    assert(dup == "abab")
    dup = dup
    assert(dup == "abab")

    /* Reassignment from literal, str, and interpolation */
    dup = "new"
    assert(dup == "new")
    const str view = "from_str"
    dup = view
    assert(dup == "from_str")
    dup = "age=${p.age}"
    assert(dup == "age=35")

    /* Move on return + clear + idempotent free */
    String moved = make_moved("neo", "c")
    assert(moved == "neo-c")
    moved.clear()
    assert(moved.len == 0 && moved == "")
    moved.free()
    moved.free()

    /* String! result */
    String lbl = maybe_label(true, "alice") catch "err"
    assert(lbl == "ok:alice")
    String fb = maybe_label(false, "bob") catch "fallback"
    assert(fb == "fallback")

    println("owned_string: OK")
    return 0
}
