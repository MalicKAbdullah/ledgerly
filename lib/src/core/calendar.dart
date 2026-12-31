/// Calendar-date arithmetic. A day is not always 24 hours: across a clock
/// change, adding a [Duration] lands on the wrong date, so dates are moved
/// and compared by their year, month and day.
DateTime addDays(DateTime date, int days) =>
    DateTime(date.year, date.month, date.day + days);

/// Whole calendar days from [from] to [to].
int daysBetween(DateTime from, DateTime to) => DateTime.utc(
  to.year,
  to.month,
  to.day,
).difference(DateTime.utc(from.year, from.month, from.day)).inDays;
