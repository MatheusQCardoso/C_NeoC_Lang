/* Positive tests for '_' discard placeholder and error-less catch blocks */

enum DiscErr : Error { Boom }

tagged union Msg {
    Ping,
    Data(i32),
}

struct Counter {
    i32 hits
}

void Counter.ignore_two(i32 _, i32 _, i32 add) {
    self.hits += add
}

T generic_ignore<T>(T _, T keep) => keep

static i32 calls = 0
static i32 bump() {
    calls += 1
    return calls
}

static i32! may_boom(bool fail_now) {
    if (fail_now) fail DiscErr.Boom
    return 42
}

static void! void_boom(bool fail_now) {
    if (fail_now) fail DiscErr.Boom
}

static map<str, i32> make_m() {
    map<str, i32> m = { "a": 1, "b": 2 }
    return m
}

static i32 catch_return_defer(i32 *log) {
    defer *log += 10
    const i32 v = may_boom(true) catch {
        *log += 1
        return -5
    }
    return v
}

static i32 cb_two(i32 _, i32 _, i32 out) {
    return out * 2
}

i32 main(void) {
    /* Multiple '_' parameters in regular, method, and generic functions */
    assert(cb_two(1, 2, 7) == 14)
    Counter c = Counter{ .hits = 0 }
    c.ignore_two(10, 20, 5)
    assert(c.hits == 5)
    assert(generic_ignore<i32>(99, 77) == 77)

    /* Multiple '_' local variable declarations + discarded map auto-free */
    i32 _ = bump()
    i32 _ = bump()
    const str _ = "unused"
    map<str, i32> _ = make_m()
    assert(calls == 2)

    /* '_' assignment discards (plain, fallible unwrap, caught) */
    _ = bump()
    _ = may_boom(false)
    _ = may_boom(true) catch {}
    assert(calls == 3)

    /* '_' in range, slice, and map for loops */
    i32 rcount = 0
    for (i32 _ in 0..<3) {
        rcount += 1
    }
    assert(rcount == 3)

    i32[3] arr = { 10, 20, 30 }
    i32 vsum = 0
    for (usize _, i32 v in arr) {
        vsum += v
    }
    assert(vsum == 60)

    usize isum = 0
    for (usize i, i32 _ in arr) {
        isum += i
    }
    assert(isum == 3)

    map<str, i32> m = make_m()
    i32 msum = 0
    for (str _, i32 v in m) {
        msum += v
    }
    assert(msum == 3)

    usize mcnt = 0
    for (str k, i32 _ in m) {
        if (k == "a" || k == "b") mcnt += 1
    }
    assert(mcnt == 2)

    /* '_' in tagged union payload binding */
    Msg msg = Msg.Data(123)
    const i32 mv = switch (msg) {
        .Ping => 0,
        .Data(i32 _) => 9,
    }
    assert(mv == 9)

    /* Guarded + unguarded fallback on the same tagged-union variant */
    const i32 mv2 = switch (msg) {
        .Ping => 0,
        .Data(i32 x) if x > 200 => x,
        .Data(i32 _) => 7,
    }
    assert(mv2 == 7)

    /* catch {}, catch (Error e) {}, catch (Error _) {}, catch { ... } */
    i32 count = 0
    may_boom(true) catch {}
    may_boom(true) catch (Error e) {}
    may_boom(true) catch (Error _) {}
    may_boom(true) catch (Error _) { count += 1 }
    may_boom(true) catch { count += 10 }
    void_boom(true) catch { count += 100 }
    assert(count == 111)

    i32 dlog = 0
    assert(catch_return_defer(&dlog) == -5)
    assert(dlog == 11)

    println("discard_catch: OK")
    return 0
}
