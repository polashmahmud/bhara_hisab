# Bhara Hisab (ভাড়া হিসাব)

A Flutter app for landlords in Bangladesh to track tenants, rent and dues. The interface is in Bangla.

**Backend:** [polashmahmud/core-api](https://github.com/polashmahmud/core-api) (Laravel). The app needs it for sign-in, sync and stored documents. The same backend serves [Bidyut Hisab](https://github.com/polashmahmud/bidyut_hisab), an electricity tracker.

## Features

- A month-by-month ledger for every tenant: rent, charges, payments and what is still owed
- Full, partial or several months' payments, with undo; collect from many tenants at once
- Advance deposits: receive, refund or use for rent
- Rent changes from a chosen month
- Fixed charges, one-off charges and electricity meter readings, with templates
- Buildings with their occupied and vacant flats
- Photos, ID cards and agreements for each tenant
- Receipts and reminders by WhatsApp or SMS, sent only when you press send
- PDF statements for a tenant or a month, and yearly reports
- A monthly notification on the day rent is due
- A step-by-step start for new accounts, and a how-to page in the settings
- Works offline and syncs across devices when back online
- A reset that clears everything in the account and starts over
- Sign-in with a mobile number and a 6-digit PIN

## Getting started

You need Flutter with Dart 3.13.5 or newer.

1. Start the backend by following the [core-api README](https://github.com/polashmahmud/core-api#getting-started).

2. Clone this repository:

   ```bash
   git clone https://github.com/polashmahmud/bhara_hisab.git
   cd bhara_hisab
   ```

3. Add the font. The app uses Li Ador Noirrit by [Lipighor](https://lipighor.com), whose licence does not allow redistribution, so it is not in this repository. **The build fails without it.** Download it and save the regular and bold Unicode files as:

   ```
   assets/fonts/LiAdorNoirrit-Regular.ttf
   assets/fonts/LiAdorNoirrit-Bold.ttf
   ```

   To use another Bangla font, save its files under the same names. PDFs use Noto Sans Bengali, which is included.

4. Run the app:

   ```bash
   flutter pub get
   flutter run
   ```

Debug builds on the Android emulator use `http://10.0.2.2:8000`. On a real phone, pass your computer's address:

```bash
flutter run --dart-define=API_URL=http://192.168.0.10:8000
```

Run the tests with `flutter test`.

## Release builds

```bash
flutter build appbundle --dart-define=API_URL=https://api.example.com
```

`API_URL` is required and must use HTTPS.

To sign with your own key, put `upload.jks` and `key.properties` in `android/` (both are ignored by git). Without them the build is signed with the debug key, which Google Play does not accept.

```properties
storeFile=upload.jks
storePassword=...
keyAlias=upload
keyPassword=...
```

## Project layout

| Path | Contents |
|---|---|
| `lib/data` | API client, local database, session, file storage and the synced `Store` |
| `lib/util/rent_calc.dart` | The ledger: what each month cost, what was paid and what is owed |
| `lib/util/rent_text.dart` | Receipt and reminder messages |
| `lib/services` | PDFs, notifications, and opening calls, SMS and WhatsApp |
| `lib/screens`, `lib/sheets` | Pages and entry forms |

## Privacy

Tenants' photos and documents are sent to the backend you configure and to no other service. Only the account that uploaded a file can download it. Files are not encrypted on the server, so whoever runs it can read them.

## Status

Tested on an Android emulator. The iOS project is included but has not been built or tested.

## License

[MIT](LICENSE). The fonts are not covered: Li Ador Noirrit has its own licence from Lipighor, and Noto Sans Bengali is under the [SIL Open Font License](assets/fonts/OFL-NotoSansBengali.txt).
