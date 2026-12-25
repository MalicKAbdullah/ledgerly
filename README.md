<div align="center">

<img src="assets/icon/icon.png" alt="Ledgerly icon" width="96">

# Ledgerly

Helps freelancers send invoices, follow payments and see what they earn.

[![Latest release](https://img.shields.io/github/v/release/MalicKAbdullah/ledgerly)](https://github.com/MalicKAbdullah/ledgerly/releases/latest)
[![MIT licence](https://img.shields.io/github/license/MalicKAbdullah/ledgerly)](LICENSE)
[Ledgerly on the Offlyne store](https://offlyne-store.vercel.app/ledgerly)

</div>

<table>
  <tr>
    <td width="33%"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/1-dark.webp"><img src="docs/screenshots/1-light.webp" alt="The Ledgerly dashboard showing outstanding and overdue amounts, this month's expenses and profit, and a six-month chart." width="100%"></picture></td>
    <td width="33%"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/2-dark.webp"><img src="docs/screenshots/2-light.webp" alt="An overdue invoice with its balance due, line items and a partial payment." width="100%"></picture></td>
    <td width="33%"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/3-dark.webp"><img src="docs/screenshots/3-light.webp" alt="A PDF invoice preview with the business name, client, line items, tax and balance." width="100%"></picture></td>
  </tr>
  <tr>
    <td align="center">What you are owed</td>
    <td align="center">Invoice and part payments</td>
    <td align="center">The PDF you send</td>
  </tr>
</table>

Ledgerly is a free, open-source invoice maker for Android. Send a client a PDF invoice, see who has not paid and what is left after expenses. There is no subscription and no account.

## Features

- **Invoices**: numbered automatically, with line items, one tax rate and a discount.
- **PDF templates**: Classic, Modern or Minimal, with your logo, shared from the app.
- **Payments**: record full or part payments and see the balance due and what is overdue.
- **Estimates**: send a quote and turn it into an invoice.
- **Recurring invoices**: weekly or monthly schedules create draft invoices when you open the app.
- **Expenses**: record costs by category and see the month's profit.
- **Clients**: keep their details and share a statement PDF.
- **Exports**: invoices and expenses as CSV files for a spreadsheet or an accountant.
- **Exact totals**: no rounding mistakes in your sums.
- **App lock and backup**: a password or fingerprint lock, a recovery key, and encrypted backups.

<table>
  <tr>
    <td width="33%"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/4-dark.webp"><img src="docs/screenshots/4-light.webp" alt="The invoice list with draft, sent, overdue and paid invoices." width="100%"></picture></td>
    <td width="33%"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/5-dark.webp"><img src="docs/screenshots/5-light.webp" alt="December expenses with totals by category." width="100%"></picture></td>
    <td width="33%"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/6-dark.webp"><img src="docs/screenshots/6-light.webp" alt="A client's page with the total billed, the amount outstanding and their invoices." width="100%"></picture></td>
  </tr>
  <tr>
    <td align="center">Every invoice by status</td>
    <td align="center">Track your expenses</td>
    <td align="center">Every client's history</td>
  </tr>
</table>

## Install

1. On your phone, open the [latest release](https://github.com/MalicKAbdullah/ledgerly/releases/latest).
2. Under Assets, download the file named `ledgerly-v<version>-arm64-v8a.apk`. It fits most phones made since 2017. If Android says the app is not compatible, download `ledgerly-v<version>-universal.apk`.
3. Open the downloaded file. Android says your browser is not allowed to install unknown apps. Tap Settings, allow it, go back and tap Install.
4. Google Play Protect may warn about an app it has not seen or ask to scan it. The source for this app is in this repository if you want to check it first.
5. Open Ledgerly, fill in your business details, add a client and create an invoice.
6. The app tells you when a new version is out. Tap the card to download it, then confirm the install. You can switch the check off in Settings.

## Privacy and permissions

Your business details, clients, invoices, estimates, payments and expenses stay on the phone in one file encrypted with AES-256-GCM. The key is kept in Android Keystore. A PDF or CSV you share is not encrypted and goes to the app you pick.

Ledgerly does not switch off Android's own app backup, so if that is on, Android may copy app files to your Google account. To move your data, use its encrypted backup.

Network requests:

- If you choose a backup folder that a cloud app syncs, that app uploads the encrypted backup.
- The app asks `api.github.com` for the latest version when it opens. You can switch this off in Settings.
- It downloads an update from GitHub only when you tap to update.

There are no accounts, ads, analytics or crash reporting.

| Permission | Why | Optional |
| --- | --- | --- |
| Internet | Update check and download | Used only for those |
| Notifications | A reminder when you open the app and invoices are overdue or due within two days | Yes |
| Biometrics, fingerprint | Unlock the app | Yes |
| Vibrate | Reminder notifications | No |
| Install packages | Hand a downloaded update to Android's installer | Used only when you update |
| Shared storage | Added to the app by a library that opens a downloaded update. The app never asks for it | Not requested |

## Limits

- It does not take payments or add payment links, and it does not send invoices by itself. You share the PDF.
- The dashboard adds up only your default currency. There is no exchange rate conversion.
- Each invoice has one tax rate. It is not tax or accounting advice, and it does not file anything.
- Overdue reminders are checked when you open the app, not in the background.
- Releases are for Android only. There is no sync and no web version.

## Questions

### Is Ledgerly free for commercial use?

Yes. It is free and open source under the MIT licence, with no ads, subscription or invoice limit.

### Does it work without internet?

Yes. PDFs are made on the phone. It goes online only to check for and download updates.

### Which currencies can I invoice in?

USD, EUR, GBP, PKR, AED, SAR, INR, CAD, AUD, JPY, CHF and KWD.

### Can I turn off the Ledgerly footer on PDFs?

Yes. Switch off PDF footer in Settings.

### How do I move to a new phone?

Export an encrypted backup, copy the file over and import it.

## Build from source

You need Flutter 3.41.3 and the Android SDK.

```sh
git clone https://github.com/MalicKAbdullah/ledgerly.git
cd ledgerly
flutter pub get
flutter test
flutter build apk --release
```

Without `android/key.properties` the release build is signed with your debug key, so it cannot update an installed copy from GitHub.

[How it works](docs/how-it-works.md) describes the design.

## More from Offlyne

- [OpenLock](https://offlyne-store.vercel.app/openlock): Keeps your private apps private. Lock any app with a PIN or fingerprint, keep its notifications private and choose when it locks.
- [Tessera](https://offlyne-store.vercel.app/tessera): Beautiful widgets for your home screen, from clocks and weather to battery and calendar, styled the way you like.
- [Vaultly](https://offlyne-store.vercel.app/vaultly): One safe place for your passwords, passkeys, cards and two-factor codes, ready to fill in when you sign in.
- [Aithra](https://offlyne-store.vercel.app/aithra): A private AI assistant that lives on your phone. Talk to it, ask about your photos and documents, and let it help with everyday tasks.
- [Budgetly](https://offlyne-store.vercel.app/budgetly): A complete picture of your money: spending, budgets, accounts and what you share with friends, all in one place.
- [Reflect](https://offlyne-store.vercel.app/reflect): A private journal for your thoughts, photos and moods over time.
- [DoseWise](https://offlyne-store.vercel.app/dosewise): Medication reminders for you and the people you care for.

## Licence

[MIT](LICENSE), copyright 2026 Abdullah Malik.
