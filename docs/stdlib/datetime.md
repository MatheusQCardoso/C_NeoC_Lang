# `neo::datetime`

```nc
include <neo::datetime>
```

Exact civil-calendar date/time conversion (Howard Hinnant algorithm), timezone offsets, calendar arithmetic, and ISO-8601 parsing/formatting.

## Types & Errors

```nc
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
```

## Functions & Methods

| Signature | Description |
| --- | --- |
| `bool datetime_is_leap_year(i32 year)` | Returns `true` if Gregorian `year` is a leap year. |
| `i32 datetime_days_in_month(i32 year, i32 month)` | Returns the number of days in `month` (`1`–`12`) for `year`. |
| `DateTime datetime_from_unix(i64 ts)` | Converts Unix epoch seconds `ts` to a UTC `DateTime`. |
| `i64 DateTime.to_unix()` | Converts this `DateTime` (accounting for `utc_offset_sec`) to Unix epoch seconds. |
| `DateTime datetime_now_utc()` | Returns current wall-clock time in UTC. |
| `DateTime datetime_now_local()` | Returns current wall-clock time with local `utc_offset_sec`. |
| `i32 DateTime.weekday()` | Returns day of week (`0` = Sunday through `6` = Saturday). |
| `DateTime DateTime.add_seconds(i64 secs)` | Returns a new `DateTime` shifted by `secs`, preserving `utc_offset_sec`. |
| `DateTime DateTime.add_days(i64 days)` | Returns a new `DateTime` shifted by `days`, preserving `utc_offset_sec`. |
| `i64 DateTime.diff_seconds(DateTime other)` | Returns signed difference `self - other` in Unix seconds. |
| `str DateTime.format_iso8601()` | Formats as ISO-8601 (`YYYY-MM-DDTHH:MM:SSZ` or `...±HH:MM`). |
| `DateTime! datetime_parse_iso8601(const str s)` | Parses `YYYY-MM-DD` or full ISO-8601 timestamp with optional `Z` or `±HH:MM` offset. Fails with `InvalidFormat` or `OutOfRange`. |

## Example

```nc
include <neo::datetime>

i32 main(void) {
    DateTime dt = datetime_parse_iso8601("2024-02-29T12:00:00Z") catch return 1
    DateTime next = dt.add_days(1)
    println("${next.format_iso8601()}")
    return 0
}
```
