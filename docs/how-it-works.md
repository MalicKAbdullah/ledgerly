# How Ledgerly works

Ledgerly is a Flutter app (Riverpod for state, go_router for navigation, pdf and printing for documents, fl_chart for the dashboard). Encryption, storage, backup, app lock and updates come from [secure-suite-core](https://github.com/MalicKAbdullah/secure-suite-core).

## Storage

All data is one file encrypted with AES-256-GCM under a random key held in the platform keystore.

## Money

Amounts are integers in minor units with an ISO 4217 currency code, so `KWD` has three decimals and `JPY` none. No floating point is used. Percentages and fractional quantities round half up, away from zero. The dashboard counts only documents in the business profile's default currency and says how many were left out.

## Documents

Invoices and estimates are numbered `PREFIX-YEAR-0001`, one sequence per prefix and year. The PDF template is stored on each invoice, so changing the default does not restyle sent invoices. Accepted estimates convert to invoices.

## Recurring invoices and reminders

When the app opens, each due period of a weekly or monthly schedule since the last run becomes a draft invoice. Also on open, a single notification a day reports sent invoices that are overdue or due within two days.

## Backups

A `.lybackup` file holds the data encrypted under its own passphrase. Automatic backup writes to a folder chosen through Android's folder picker.

## Store build

`flutter build apk --release --dart-define=OFFLYNE_STORE=fdroid` removes the update check, for stores that deliver updates themselves.
