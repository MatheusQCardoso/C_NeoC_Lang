/* Positive tests for unified owned/borrowed str and standalone interp */

struct Person {
    str first
    str last
    i32 age
}

const str Person.full_name() => "${self.first} ${self.last}"
bool Person.is_adult() => self.age >= 18

bool str.is_empty() => self.len == 0

static usize take_str(const str s) => s.len

static str make_moved(const str a, const str b) {
    str out = "${a}-${b}"
    return out
}

static str! maybe_label(bool ok, const str name) {
    if (!ok) fail EmptyError
    return "ok:${name}"
}

i32 main(void) {
    /* User's exact Person example — single unified `str` type */
    Person p = { "John", "Doe", 35 }
    println("${p.full_name()} is an adult? ${p.is_adult()}")
    assert(p.full_name() == "John Doe")
    assert("John Doe" == p.full_name())
    assert(p.full_name() != "Jane Doe")
    assert(!p.full_name().is_empty())
    assert(p.full_name().len == 8)
    assert(p.full_name()[0] == 'J')

    if (p.full_name() == "John Doe") {
        assert(take_str(p.full_name()) == 8)
    } else {
        assert(false)
    }

    /* const str auto-drop + nested interpolation */
    const str nested = "name=${p.full_name()}!"
    assert(nested == "name=John Doe!")
    assert(nested.len == 14)
    assert(nested[0] == 'n')
    assert(strlen(nested.cstr()) == 14)
    assert(strcmp(nested.cstr(), "name=John Doe!") == 0)

    /* Borrowed literal promoted to owned + deep clone + long string */
    str a = "hi"
    str b = a
    b.push_str(", ")
    b.push_str(p.full_name())
    b.push_char('!')
    assert(a == "hi")
    assert(b == "hi, John Doe!")

    /* Clone owned str: mutating b2 must not mutate b */
    str b2 = b
    b2.push_str("!!")
    assert(b == "hi, John Doe!")
    assert(b2 == "hi, John Doe!!!")

    str long_s = "${b} ${b} ${b} ${b} ${b} ${b}"
    assert(long_s.len == b.len * 6 + 5)
    assert(strlen(long_s.cstr()) == long_s.len)
    assert(take_str(long_s) == long_s.len)

    /* Self-push and self-assignment safety */
    str dup = "ab"
    dup.push_str(dup)
    assert(dup == "abab")
    dup = dup
    assert(dup == "abab")

    /* Reassignment between literal, borrowed view, and owned interp */
    dup = "new"
    assert(dup == "new")
    const str view = "from_str"
    dup = view
    assert(dup == "from_str")
    dup = "age=${p.age}"
    assert(dup == "age=35")

    /* Move on return + clear + idempotent free */
    str moved = make_moved("neo", "c")
    assert(moved == "neo-c")
    moved.clear()
    assert(moved.len == 0 && moved == "")
    moved.free()
    moved.free()

    /* str! result */
    str lbl = maybe_label(true, "alice") catch "err"
    assert(lbl == "ok:alice")
    str fb = maybe_label(false, "bob") catch "fallback"
    assert(fb == "fallback")

    println("owned_string: OK")
    return 0
}
