/* Pure-NeoC linear-time Thompson NFA regex engine (include <neo::regex>) */

enum RegexError : Error {
    InvalidPattern,
    UnmatchedParen,
    UnmatchedBracket,
    InvalidEscape,
    InvalidQuantifier,
    OutOfMemory,
}

enum ReOp : u8 {
    Match,
    Jump,
    Split,
    Char,
    Any,
    Class,
    AnchorStart,
    AnchorEnd,
}

struct ReClass {
    u64[4] bits
}

struct ReState {
    ReOp op
    u8 ch
    i32 class_idx
    i32 out
    i32 out1
}

struct ReFrag {
    i32 start
    i32 patch
}

struct Regex {
    ReState *states
    usize state_len; usize state_cap
    ReClass *classes
    usize class_len; usize class_cap
    i32 start
}

struct RegexMatch {
    bool matched
    usize start
    usize end
}

static void rec_set_bit(ReClass *cl, u8 c) {
    cl->bits[(usize)c >> 6] |= ((u64)1 << ((u64)c & 63))
}

static bool rec_has_bit(const ReClass *cl, u8 c) {
    return (cl->bits[(usize)c >> 6] & ((u64)1 << ((u64)c & 63))) != 0
}

static void rec_invert(ReClass *cl) {
    for (usize i = 0; i < 4; ++i) cl->bits[i] = ~cl->bits[i]
}

static void rec_add_range(ReClass *cl, u8 lo, u8 hi) {
    for (u32 c = (u32)lo; c <= (u32)hi; ++c) rec_set_bit(cl, (u8)c)
}

static void rec_add_builtin(ReClass *cl, u8 code) {
    const bool neg = (code == 'D' || code == 'W' || code == 'S')
    ReClass tmp = ReClass{ .bits = { 0, 0, 0, 0 } }
    if (code == 'd' || code == 'D') {
        rec_add_range(&tmp, '0', '9')
    } else if (code == 'w' || code == 'W') {
        rec_add_range(&tmp, '0', '9')
        rec_add_range(&tmp, 'A', 'Z')
        rec_add_range(&tmp, 'a', 'z')
        rec_set_bit(&tmp, '_')
    } else if (code == 's' || code == 'S') {
        rec_set_bit(&tmp, ' ')
        rec_set_bit(&tmp, '\t')
        rec_set_bit(&tmp, '\n')
        rec_set_bit(&tmp, '\r')
        rec_set_bit(&tmp, 11)
        rec_set_bit(&tmp, 12)
    }
    if (neg) rec_invert(&tmp)
    for (usize i = 0; i < 4; ++i) cl->bits[i] |= tmp.bits[i]
}

/// Frees compiled NFA state and character-class buffers.
void Regex.free() {
    if (self.states != nil) free(self.states)
    if (self.classes != nil) free(self.classes)
    self.states = nil; self.classes = nil
    self.state_len = 0; self.state_cap = 0
    self.class_len = 0; self.class_cap = 0
    self.start = -1
}

struct ReCompiler {
    str pat
    usize pos
    Regex re
}

static i32! rc_emit(ReCompiler *c, ReOp op, u8 ch, i32 cidx, i32 o, i32 o1) {
    if (c->re.state_len == c->re.state_cap) {
        const usize ncap = (c->re.state_cap > 0) ? c->re.state_cap * 2 : 32
        ReState *ns = malloc<ReState>(ncap) catch {
            fail RegexError.OutOfMemory
        }
        if (c->re.state_len > 0 && c->re.states != nil) {
            memcpy(ns, c->re.states, c->re.state_len * sizeof(ReState))
        }
        if (c->re.states != nil) free(c->re.states)
        c->re.states = ns
        c->re.state_cap = ncap
    }
    const i32 idx = (i32)c->re.state_len
    c->re.states[idx] = ReState{
        .op = op, .ch = ch, .class_idx = cidx, .out = o, .out1 = o1
    }
    c->re.state_len += 1
    return idx
}

static i32! rc_add_class(ReCompiler *c, ReClass cl) {
    if (c->re.class_len == c->re.class_cap) {
        const usize ncap = (c->re.class_cap > 0) ? c->re.class_cap * 2 : 8
        ReClass *nc = malloc<ReClass>(ncap) catch {
            fail RegexError.OutOfMemory
        }
        if (c->re.class_len > 0 && c->re.classes != nil) {
            memcpy(nc, c->re.classes, c->re.class_len * sizeof(ReClass))
        }
        if (c->re.classes != nil) free(c->re.classes)
        c->re.classes = nc
        c->re.class_cap = ncap
    }
    const i32 idx = (i32)c->re.class_len
    c->re.classes[idx] = cl
    c->re.class_len += 1
    return idx
}

static i32 rc_slot(i32 st, i32 which) => st * 2 + which

static i32 rc_get_slot(ReCompiler *c, i32 ref) {
    const i32 st = ref / 2
    return ((ref & 1) == 0) ? c->re.states[st].out : c->re.states[st].out1
}

static void rc_set_slot(ReCompiler *c, i32 ref, i32 val) {
    const i32 st = ref / 2
    if ((ref & 1) == 0) c->re.states[st].out = val
    else c->re.states[st].out1 = val
}

static void rc_patch(ReCompiler *c, i32 list, i32 target) {
    i32 cur = list
    while (cur >= 0) {
        const i32 nxt = rc_get_slot(c, cur)
        rc_set_slot(c, cur, target)
        cur = nxt
    }
}

static i32 rc_append(ReCompiler *c, i32 a, i32 b) {
    if (a < 0) return b
    if (b < 0) return a
    i32 cur = a
    while (true) {
        const i32 nxt = rc_get_slot(c, cur)
        if (nxt < 0) break
        cur = nxt
    }
    rc_set_slot(c, cur, b)
    return a
}

static u8 rc_unescape(u8 e) {
    if (e == 'n') return '\n'
    if (e == 'r') return '\r'
    if (e == 't') return '\t'
    return e
}

static ReFrag! rc_parse_class(ReCompiler *c) {
    c->pos += 1
    bool neg = false
    if (c->pos < c->pat.len && c->pat[c->pos] == '^') {
        neg = true
        c->pos += 1
    }
    ReClass cl = ReClass{ .bits = { 0, 0, 0, 0 } }
    bool has_any = false
    while (c->pos < c->pat.len && (c->pat[c->pos] != ']' || !has_any)) {
        has_any = true
        u8 ch = c->pat[c->pos]
        c->pos += 1
        if (ch == '\\') {
            if (c->pos >= c->pat.len) fail RegexError.InvalidEscape
            const u8 e = c->pat[c->pos]
            c->pos += 1
            if (e == 'd' || e == 'D' || e == 'w' || e == 'W' ||
                e == 's' || e == 'S') {
                rec_add_builtin(&cl, e)
                continue
            }
            ch = rc_unescape(e)
        }
        if (c->pos + 1 < c->pat.len && c->pat[c->pos] == '-' &&
            c->pat[c->pos + 1] != ']') {
            c->pos += 1
            u8 hi = c->pat[c->pos]
            c->pos += 1
            if (hi == '\\' && c->pos < c->pat.len) {
                hi = rc_unescape(c->pat[c->pos])
                c->pos += 1
            }
            if (ch <= hi) rec_add_range(&cl, ch, hi)
        } else {
            rec_set_bit(&cl, ch)
        }
    }
    if (c->pos >= c->pat.len || c->pat[c->pos] != ']') {
        fail RegexError.UnmatchedBracket
    }
    c->pos += 1
    if (neg) rec_invert(&cl)
    const i32 cidx = rc_add_class(c, cl)?
    const i32 st = rc_emit(c, .Class, 0, cidx, -1, -1)?
    return ReFrag{ .start = st, .patch = rc_slot(st, 0) }
}

static ReFrag! rc_parse_alt(ReCompiler *c)

static ReFrag! rc_parse_atom(ReCompiler *c) {
    if (c->pos >= c->pat.len) fail RegexError.InvalidPattern
    const u8 ch = c->pat[c->pos]
    if (ch == '(') {
        c->pos += 1
        ReFrag inner = rc_parse_alt(c)?
        if (c->pos >= c->pat.len || c->pat[c->pos] != ')') {
            fail RegexError.UnmatchedParen
        }
        c->pos += 1
        return inner
    }
    if (ch == '[') {
        ReFrag cl = rc_parse_class(c)?
        return cl
    }
    if (ch == '.') {
        c->pos += 1
        const i32 st = rc_emit(c, .Any, 0, -1, -1, -1)?
        return ReFrag{ .start = st, .patch = rc_slot(st, 0) }
    }
    if (ch == '^') {
        c->pos += 1
        const i32 st = rc_emit(c, .AnchorStart, 0, -1, -1, -1)?
        return ReFrag{ .start = st, .patch = rc_slot(st, 0) }
    }
    if (ch == '$') {
        c->pos += 1
        const i32 st = rc_emit(c, .AnchorEnd, 0, -1, -1, -1)?
        return ReFrag{ .start = st, .patch = rc_slot(st, 0) }
    }
    if (ch == '\\') {
        c->pos += 1
        if (c->pos >= c->pat.len) fail RegexError.InvalidEscape
        const u8 e = c->pat[c->pos]
        c->pos += 1
        if (e == 'd' || e == 'D' || e == 'w' || e == 'W' ||
            e == 's' || e == 'S') {
            ReClass cl = ReClass{ .bits = { 0, 0, 0, 0 } }
            rec_add_builtin(&cl, e)
            const i32 cidx = rc_add_class(c, cl)?
            const i32 st = rc_emit(c, .Class, 0, cidx, -1, -1)?
            return ReFrag{ .start = st, .patch = rc_slot(st, 0) }
        }
        const i32 st = rc_emit(c, .Char, rc_unescape(e), -1, -1, -1)?
        return ReFrag{ .start = st, .patch = rc_slot(st, 0) }
    }
    if (ch == '*' || ch == '+' || ch == '?') {
        fail RegexError.InvalidQuantifier
    }
    c->pos += 1
    const i32 st = rc_emit(c, .Char, ch, -1, -1, -1)?
    return ReFrag{ .start = st, .patch = rc_slot(st, 0) }
}

static ReFrag! rc_parse_quant(ReCompiler *c) {
    ReFrag f = rc_parse_atom(c)?
    while (c->pos < c->pat.len) {
        const u8 q = c->pat[c->pos]
        if (q == '*') {
            c->pos += 1
            const i32 sp = rc_emit(c, .Split, 0, -1, f.start, -1)?
            rc_patch(c, f.patch, sp)
            f = ReFrag{ .start = sp, .patch = rc_slot(sp, 1) }
        } else if (q == '+') {
            c->pos += 1
            const i32 sp = rc_emit(c, .Split, 0, -1, f.start, -1)?
            rc_patch(c, f.patch, sp)
            f = ReFrag{ .start = f.start, .patch = rc_slot(sp, 1) }
        } else if (q == '?') {
            c->pos += 1
            const i32 sp = rc_emit(c, .Split, 0, -1, f.start, -1)?
            f = ReFrag{
                .start = sp,
                .patch = rc_append(c, f.patch, rc_slot(sp, 1)),
            }
        } else {
            break
        }
    }
    return f
}

static ReFrag! rc_parse_concat(ReCompiler *c) {
    bool has = false
    ReFrag acc = ReFrag{ .start = -1, .patch = -1 }
    while (c->pos < c->pat.len) {
        const u8 ch = c->pat[c->pos]
        if (ch == '|' || ch == ')') break
        ReFrag part = rc_parse_quant(c)?
        if (!has) {
            acc = part
            has = true
        } else {
            rc_patch(c, acc.patch, part.start)
            acc.patch = part.patch
        }
    }
    if (!has) {
        const i32 st = rc_emit(c, .Jump, 0, -1, -1, -1)?
        return ReFrag{ .start = st, .patch = rc_slot(st, 0) }
    }
    return acc
}

static ReFrag! rc_parse_alt(ReCompiler *c) {
    ReFrag acc = rc_parse_concat(c)?
    while (c->pos < c->pat.len && c->pat[c->pos] == '|') {
        c->pos += 1
        ReFrag rhs = rc_parse_concat(c)?
        const i32 sp = rc_emit(c, .Split, 0, -1, acc.start, rhs.start)?
        acc = ReFrag{
            .start = sp,
            .patch = rc_append(c, acc.patch, rhs.patch),
        }
    }
    return acc
}

/// Compiles `pattern` into a linear-time Thompson NFA; call `free()`.
Regex! regex_compile(const str pattern) {
    ReCompiler c = ReCompiler{
        .pat = pattern, .pos = 0,
        .re = {0},
    }
    ReFrag root = rc_parse_alt(&c) catch {
        c.re.free()
        fail RegexError.InvalidPattern
    }
    if (c.pos != pattern.len) {
        c.re.free()
        fail RegexError.UnmatchedParen
    }
    const i32 m = rc_emit(&c, .Match, 0, -1, -1, -1) catch {
        c.re.free()
        fail RegexError.OutOfMemory
    }
    rc_patch(&c, root.patch, m)
    c.re.start = root.start
    return c.re
}

struct ReRunner {
    const Regex *re
    i32 *curr; i32 *next
    usize curr_len; usize next_len
    u32 *vis
    u32 gen
}

static void rr_add(ReRunner *r, i32 st, const str text, usize pos) {
    if (st < 0 || r->vis[st] == r->gen) return
    r->vis[st] = r->gen
    const ReState s = r->re->states[st]
    if (s.op == .Jump) { rr_add(r, s.out, text, pos); return }
    if (s.op == .Split) {
        rr_add(r, s.out, text, pos)
        rr_add(r, s.out1, text, pos)
        return
    }
    if (s.op == .AnchorStart) {
        if (pos == 0) rr_add(r, s.out, text, pos)
        return
    }
    if (s.op == .AnchorEnd) {
        if (pos == text.len) rr_add(r, s.out, text, pos)
        return
    }
    r->next[r->next_len] = st
    r->next_len += 1
}

static bool rr_has_match(const ReRunner *r) {
    for (usize i = 0; i < r->curr_len; ++i) {
        if (r->re->states[r->curr[i]].op == .Match) return true
    }
    return false
}

static void rr_step(ReRunner *r, u8 ch, const str text, usize next_pos) {
    r->gen += 1
    if (r->gen == 0) {
        memset(r->vis, 0, r->re->state_len * sizeof(u32))
        r->gen = 1
    }
    r->next_len = 0
    for (usize i = 0; i < r->curr_len; ++i) {
        const ReState s = r->re->states[r->curr[i]]
        bool ok = false
        if (s.op == .Char) ok = (ch == s.ch)
        else if (s.op == .Any) ok = (ch != '\n')
        else if (s.op == .Class) {
            ok = rec_has_bit(&r->re->classes[s.class_idx], ch)
        }
        if (ok) rr_add(r, s.out, text, next_pos)
    }
    i32 *tmp = r->curr
    r->curr = r->next
    r->next = tmp
    r->curr_len = r->next_len
}

static void rr_seed(ReRunner *r, const str text, usize pos) {
    r->gen += 1
    if (r->gen == 0) {
        memset(r->vis, 0, r->re->state_len * sizeof(u32))
        r->gen = 1
    }
    r->next_len = 0
    rr_add(r, r->re->start, text, pos)
    i32 *tmp = r->curr
    r->curr = r->next
    r->next = tmp
    r->curr_len = r->next_len
}

static bool rr_init(ReRunner *r, const Regex *re) {
    r->re = re; r->curr = nil; r->next = nil; r->vis = nil
    r->curr_len = 0; r->next_len = 0; r->gen = 0
    if (re->state_len == 0) return false
    r->curr = malloc<i32>(re->state_len) catch { return false }
    r->next = malloc<i32>(re->state_len) catch { free(r->curr); return false }
    r->vis = calloc<u32>(re->state_len) catch {
        free(r->curr); free(r->next); return false
    }
    return true
}

static void rr_free(ReRunner *r) {
    if (r->curr != nil) free(r->curr)
    if (r->next != nil) free(r->next)
    if (r->vis != nil) free(r->vis)
}

/// Returns true if the regex matches anywhere inside `text` in O(n*m).
bool Regex.is_match(const str text) {
    ReRunner r = {0}
    if (!rr_init(&r, self)) return false
    defer rr_free(&r)
    for (usize pos = 0; pos <= text.len; ++pos) {
        if (pos == 0) {
            rr_seed(&r, text, 0)
        } else {
            r.gen += 1
            if (r.gen == 0) {
                memset(r.vis, 0, self.state_len * sizeof(u32))
                r.gen = 1
            }
            r.next_len = 0
            rr_add(&r, self.start, text, pos)
            for (usize i = 0; i < r.curr_len; ++i) {
                const ReState s = self.states[r.curr[i]]
                bool ok = false
                const u8 ch = text[pos - 1]
                if (s.op == .Char) ok = (ch == s.ch)
                else if (s.op == .Any) ok = (ch != '\n')
                else if (s.op == .Class) {
                    ok = rec_has_bit(&self.classes[s.class_idx], ch)
                }
                if (ok) rr_add(&r, s.out, text, pos)
            }
            i32 *tmp = r.curr
            r.curr = r.next
            r.next = tmp
            r.curr_len = r.next_len
        }
        if (rr_has_match(&r)) return true
    }
    return false
}

/// Finds the earliest leftmost-longest match in `text` from byte `start`.
RegexMatch Regex.find(const str text, usize start = 0) {
    RegexMatch none = RegexMatch{ .matched = false, .start = 0, .end = 0 }
    if (start > text.len) return none
    ReRunner r = {0}
    if (!rr_init(&r, self)) return none
    defer rr_free(&r)
    for (usize s = start; s <= text.len; ++s) {
        rr_seed(&r, text, s)
        bool found = false
        usize best = s
        if (rr_has_match(&r)) {
            found = true
            best = s
        }
        for (usize p = s; p < text.len && r.curr_len > 0; ++p) {
            rr_step(&r, text[p], text, p + 1)
            if (rr_has_match(&r)) {
                found = true
                best = p + 1
            }
        }
        if (found) return RegexMatch{ .matched = true, .start = s, .end = best }
    }
    return none
}

/// Returns a new string with every non-overlapping match replaced by `repl`.
str Regex.replace_all(const str text, const str repl) {
    str out = ""
    usize pos = 0
    while (pos <= text.len) {
        const RegexMatch m = self->find(text, pos)
        if (!m.matched) {
            for (usize i = pos; i < text.len; ++i) out.push_char(text[i])
            break
        }
        for (usize i = pos; i < m.start; ++i) out.push_char(text[i])
        out.push_str(repl)
        if (m.end > m.start) {
            pos = m.end
        } else {
            if (m.start < text.len) out.push_char(text[m.start])
            pos = m.start + 1
        }
    }
    return out
}

/// Compiles `pattern`, tests whether it matches `text`, and frees the NFA.
bool! regex_match(const str pattern, const str text) {
    Regex re = regex_compile(pattern)?
    defer re.free()
    return re.is_match(text)
}

/// Compiles `pattern`, returns its first match in `text`, and frees the NFA.
RegexMatch! regex_find(const str pattern, const str text) {
    Regex re = regex_compile(pattern)?
    defer re.free()
    return re.find(text, 0)
}

test "regex nfa match find classes alternation replace" {
    assert((regex_match("^a+b*c?$", "aaabb") catch { false }) == true)
    assert((regex_match("^a+b*c?$", "bb") catch { false }) == false)
    assert((regex_match("(cat|dog)s?", "two dogs") catch { false }) == true)
    assert((regex_match("^\\w+@\\w+\\.\\w+$", "hi@neo.c") catch { false }))

    Regex num = regex_compile("\\d+") catch { assert(false) }
    defer num.free()
    const RegexMatch m = num.find("id=4209, ok", 0)
    assert(m.matched && m.start == 3 && m.end == 7)

    str rep = num.replace_all("a1 b22 c333", "#")
    assert(rep == "a# b# c#")

    Regex cls = regex_compile("[^a-z]+") catch { assert(false) }
    defer cls.free()
    const RegexMatch mc = cls.find("abc_123xyz", 0)
    assert(mc.matched && mc.start == 3 && mc.end == 7)
}
