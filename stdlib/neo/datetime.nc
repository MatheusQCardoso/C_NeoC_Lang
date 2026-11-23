/* Pure-NeoC civil DateTime & ISO-8601 utilities (include <neo::datetime>) */

enum DateTimeError : Error {
    InvalidFormat,
    OutOfRange,
}

struct DateTime {
    i32 year
    i32 month
    i32 day
    i32 hour
    i32 minute
    i32 second
    i32 utc_offset_sec
}

/// Returns true if Gregorian `year` is a leap year.
bool datetime_is_leap_year(i32 year) {
    return (year % 4 == 0 && year % 100 != 0) || (year % 400 == 0)
}

/// Returns the number of days in `month` (1-12) for `year`.
i32 datetime_days_in_month(i32 year, i32 month) {
    if (month == 2) return datetime_is_leap_year(year) ? 29 : 28
    if (month == 4 || month == 6 || month == 9 || month == 11) return 30
    return 31
}

/* Howard Hinnant's exact civil-calendar <-> days-since-1970-01-01 */
static i64 dt_days_from_civil(i32 y_in, i32 m_in, i32 d_in) {
    i64 y = (i64)y_in
    i64 m = (i64)m_in
    i64 d = (i64)d_in
    if (m <= 2) y -= 1
    const i64 era = (y >= 0 ? y : y - 399) / 400
    const i64 yoe = y - era * 400
    const i64 mp = m + (m > 2 ? -3 : 9)
    const i64 doy = (153 * mp + 2) / 5 + d - 1
    const i64 doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
    return era * 146097 + doe - 719468
}

static void dt_civil_from_days(i64 z_in, i32 *oy, i32 *om, i32 *od) {
    const i64 z = z_in + 719468
    const i64 era = (z >= 0 ? z : z - 146096) / 146097
    const i64 doe = z - era * 146097
    const i64 yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
    i64 y = yoe + era * 400
    const i64 doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
    const i64 mp = (5 * doy + 2) / 153
    const i64 d = doy - (153 * mp + 2) / 5 + 1
    const i64 m = mp + (mp < 10 ? 3 : -9)
    if (m <= 2) y += 1
    *oy = (i32)y
    *om = (i32)m
    *od = (i32)d
}

/// Converts Unix epoch seconds `ts` to a UTC `DateTime`.
DateTime datetime_from_unix(i64 ts) {
    i64 days = ts / 86400
    i64 rem = ts % 86400
    if (rem < 0) {
        rem += 86400
        days -= 1
    }
    i32 y = 1970
    i32 m = 1
    i32 d = 1
    dt_civil_from_days(days, &y, &m, &d)
    const i32 hh = (i32)(rem / 3600)
    const i32 mm = (i32)((rem % 3600) / 60)
    const i32 ss = (i32)(rem % 60)
    return DateTime{
        .year = y, .month = m, .day = d,
        .hour = hh, .minute = mm, .second = ss,
        .utc_offset_sec = 0,
    }
}

/// Converts this `DateTime` (with `utc_offset_sec`) to Unix epoch seconds.
i64 DateTime.to_unix() {
    const i64 days = dt_days_from_civil(self.year, self.month, self.day)
    const i64 secs = days * 86400 +
                     (i64)self.hour * 3600 +
                     (i64)self.minute * 60 +
                     (i64)self.second
    return secs - (i64)self.utc_offset_sec
}

/// Returns the current system wall-clock time in UTC.
DateTime datetime_now_utc() {
    const i64 ts = (i64)time(nil)
    return datetime_from_unix(ts)
}

/// Returns the current system wall-clock time with local UTC offset.
DateTime datetime_now_local() {
    const time_t raw = time(nil)
    const DateTime utc = datetime_from_unix((i64)raw)
    struct tm *lt = localtime(&raw)
    if (lt == nil) return utc
    const i64 ldays = dt_days_from_civil((i32)(lt->tm_year + 1900),
                                         (i32)(lt->tm_mon + 1),
                                         (i32)lt->tm_mday)
    const i64 lsecs = ldays * 86400 + (i64)lt->tm_hour * 3600 +
                      (i64)lt->tm_min * 60 + (i64)lt->tm_sec
    const i32 off = (i32)(lsecs - (i64)raw)
    return DateTime{
        .year = (i32)(lt->tm_year + 1900),
        .month = (i32)(lt->tm_mon + 1),
        .day = (i32)lt->tm_mday,
        .hour = (i32)lt->tm_hour,
        .minute = (i32)lt->tm_min,
        .second = (i32)lt->tm_sec,
        .utc_offset_sec = off,
    }
}

/// Returns day of week with Sunday = 0 through Saturday = 6.
i32 DateTime.weekday() {
    const i64 z = dt_days_from_civil(self.year, self.month, self.day)
    i64 w = (z + 4) % 7
    if (w < 0) w += 7
    return (i32)w
}

/// Returns a new `DateTime` shifted by `secs`, preserving `utc_offset_sec`.
DateTime DateTime.add_seconds(i64 secs) {
    const i64 off = (i64)self.utc_offset_sec
    DateTime dt = datetime_from_unix(self->to_unix() + secs + off)
    dt.utc_offset_sec = self.utc_offset_sec
    return dt
}

/// Returns a new `DateTime` shifted by `days`, preserving `utc_offset_sec`.
DateTime DateTime.add_days(i64 days) => self->add_seconds(days * 86400)

/// Returns the signed difference `self - other` in Unix seconds.
i64 DateTime.diff_seconds(DateTime other) {
    return self->to_unix() - other.to_unix()
}

/// Formats this `DateTime` as ISO-8601 (`...Z` or `...±HH:MM`).
str DateTime.format_iso8601() {
    u8[64] buf
    if (self.utc_offset_sec == 0) {
        const i32 n = snprintf((char *)buf, 64,
                               "%04d-%02d-%02dT%02d:%02d:%02dZ",
                               self.year, self.month, self.day,
                               self.hour, self.minute, self.second)
        str out = ""
        for (i32 i = 0; i < n && i < 63; ++i) out.push_char(buf[i])
        return out
    }
    const i32 off = self.utc_offset_sec
    const char sgn = (off >= 0) ? '+' : '-'
    const i32 abs_off = (off >= 0) ? off : -off
    const i32 oh = abs_off / 3600
    const i32 om = (abs_off % 3600) / 60
    const i32 n = snprintf((char *)buf, 64,
                           "%04d-%02d-%02dT%02d:%02d:%02d%c%02d:%02d",
                           self.year, self.month, self.day,
                           self.hour, self.minute, self.second,
                           sgn, oh, om)
    str out = ""
    for (i32 i = 0; i < n && i < 63; ++i) out.push_char(buf[i])
    return out
}

static i32! dt_parse_digits(const str s, usize pos, usize count) {
    if (pos + count > s.len) fail DateTimeError.InvalidFormat
    i32 v = 0
    for (usize i = 0; i < count; ++i) {
        const u8 ch = s[pos + i]
        if (ch < '0' || ch > '9') fail DateTimeError.InvalidFormat
        v = v * 10 + (i32)(ch - '0')
    }
    return v
}

/// Parses ISO-8601 date (`YYYY-MM-DD`) or timestamp with optional TZ offset.
/// Fails with `DateTimeError.InvalidFormat` or `DateTimeError.OutOfRange`.
DateTime! datetime_parse_iso8601(const str s) {
    if (s.len < 10) fail DateTimeError.InvalidFormat
    if (s[4] != '-' || s[7] != '-') fail DateTimeError.InvalidFormat
    const i32 y = dt_parse_digits(s, 0, 4)?
    const i32 m = dt_parse_digits(s, 5, 2)?
    const i32 d = dt_parse_digits(s, 8, 2)?
    if (m < 1 || m > 12) fail DateTimeError.OutOfRange
    if (d < 1 || d > datetime_days_in_month(y, m)) {
        fail DateTimeError.OutOfRange
    }
    i32 hh = 0
    i32 mm = 0
    i32 ss = 0
    i32 off = 0
    if (s.len > 10) {
        if (s.len < 19) fail DateTimeError.InvalidFormat
        if (s[10] != 'T' && s[10] != ' ') fail DateTimeError.InvalidFormat
        if (s[13] != ':' || s[16] != ':') fail DateTimeError.InvalidFormat
        hh = dt_parse_digits(s, 11, 2)?
        mm = dt_parse_digits(s, 14, 2)?
        ss = dt_parse_digits(s, 17, 2)?
        if (hh > 23 || mm > 59 || ss > 59) fail DateTimeError.OutOfRange
        if (s.len > 19) {
            const u8 tz = s[19]
            if (tz == 'Z' || tz == 'z') {
                off = 0
            } else if (tz == '+' || tz == '-') {
                if (s.len < 25 || s[22] != ':') {
                    fail DateTimeError.InvalidFormat
                }
                const i32 oh = dt_parse_digits(s, 20, 2)?
                const i32 om = dt_parse_digits(s, 23, 2)?
                off = oh * 3600 + om * 60
                if (tz == '-') off = -off
            } else {
                fail DateTimeError.InvalidFormat
            }
        }
    }
    return DateTime{
        .year = y, .month = m, .day = d,
        .hour = hh, .minute = mm, .second = ss,
        .utc_offset_sec = off,
    }
}

test "datetime civil unix iso8601 roundtrip" {
    assert(datetime_is_leap_year(2024))
    assert(!datetime_is_leap_year(1900))
    assert(datetime_is_leap_year(2000))
    assert(datetime_days_in_month(2024, 2) == 29)
    assert(datetime_days_in_month(2025, 2) == 28)

    const DateTime ep = datetime_from_unix(0)
    assert(ep.year == 1970 && ep.month == 1 && ep.day == 1)
    assert(ep.weekday() == 4)
    assert(ep.to_unix() == 0)

    const DateTime pre = datetime_from_unix(-86400)
    assert(pre.year == 1969 && pre.month == 12 && pre.day == 31)
    assert(pre.to_unix() == -86400)

    const DateTime leap = datetime_parse_iso8601("2024-02-29T12:34:56Z") catch {
        assert(false)
        return
    }
    str iso = leap.format_iso8601()
    assert(iso == "2024-02-29T12:34:56Z")
    const DateTime next = leap.add_days(1)
    str niso = next.format_iso8601()
    assert(niso == "2024-03-01T12:34:56Z")
    assert(next.diff_seconds(leap) == 86400)

    const DateTime tz =
        datetime_parse_iso8601("2026-12-26T21:00:00-03:00") catch {
        assert(false)
        return
    }
    assert(tz.utc_offset_sec == -10800)
    str tziso = tz.format_iso8601()
    assert(tziso == "2026-12-26T21:00:00-03:00")
    const DateTime utc_ref =
        datetime_parse_iso8601("2026-12-27T00:00:00Z") catch {
        assert(false)
        return
    }
    assert(tz.to_unix() == utc_ref.to_unix())

    const DateTime now_u = datetime_now_utc()
    const DateTime now_l = datetime_now_local()
    assert(now_u.year >= 2024 && now_l.year >= 2024)
}
