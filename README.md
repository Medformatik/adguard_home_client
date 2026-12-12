<h1 align="center">
  <img src="assets/images/readme.png" width="100%" alt="AdGuard Home Client" />
</h1>

<p align="center">
  An Android remote for <a href="https://github.com/AdguardTeam/AdGuardHome">AdGuard Home</a>.<br />
  Check DNS traffic, pause filtering and switch between servers.
</p>

<p align="center">
  <strong><a href="https://play.google.com/store/apps/details?id=de.medformatik.adguard_home_client">Google Play</a></strong> &nbsp;·&nbsp;
  <strong><a href="https://github.com/Medformatik/adguard_home_client/releases/latest/download/app-release.apk">Signed APK</a></strong> &nbsp;·&nbsp;
  <strong><a href="https://apps.obtainium.imranr.dev/redirect?r=obtainium%3A%2F%2Fadd%2Fhttps%3A%2F%2Fgithub.com%2FMedformatik%2Fadguard_home_client">Obtainium</a></strong>
</p>

<p align="center">
  <img src="assets/images/play-store/screenshots/phone/01-dashboard.png" width="32%" alt="Dashboard with protection switches, a DNS traffic chart and the number of blocked requests" />
  <img src="assets/images/play-store/screenshots/phone/02-log.png" width="32%" alt="Query log in dark mode showing allowed and blocked domains with their client addresses" />
  <img src="assets/images/play-store/screenshots/phone/03-servers.png" width="32%" alt="Server switcher with Home, Office, Studio and the combined Unified view" />
</p>

<details>
<summary>More phone and tablet screenshots</summary>

<p align="center">
  <img src="assets/images/play-store/screenshots/phone/04-pause.png" width="32%" alt="Pause protection for a set time or until manually resumed" />
  <img src="assets/images/play-store/screenshots/phone/05-clients.png" width="32%" alt="Filtering settings for two devices" />
  <img src="assets/images/play-store/screenshots/phone/06-filters.png" width="32%" alt="Blocklist subscriptions and rule counts" />
</p>
<p align="center">
  <img src="assets/images/play-store/screenshots/phone/07-services.png" width="32%" alt="Switches for blocking individual services" />
  <img src="assets/images/play-store/screenshots/phone/08-privacy.png" width="32%" alt="Separate retention settings for query logs and statistics" />
  <img src="assets/images/play-store/screenshots/tablet-10/04-services.png" width="32%" alt="Weekly service schedule on a 10-inch tablet" />
</p>
<p align="center">
  <img src="assets/images/play-store/screenshots/tablet-7/01-dashboard.png" width="32%" alt="Traffic and filtering charts on a 7-inch tablet" />
  <img src="assets/images/play-store/screenshots/tablet-7/02-log.png" width="32%" alt="Tablet view of DNS queries with domain and client search" />
  <img src="assets/images/play-store/screenshots/tablet-7/03-dns.png" width="32%" alt="Tablet view of DNS resolvers, runtime configuration and diagnostics" />
</p>

</details>

<details>
<summary>Install or update outside Google Play</summary>

The [latest GitHub release](https://github.com/Medformatik/adguard_home_client/releases/latest) includes a signed `app-release.apk`. To track updates with Obtainium, use the link above or paste this address into **Add App → App source URL**.

```text
https://github.com/Medformatik/adguard_home_client
```

</details>

## Get started

The app runs on **Android 7.0 or later**. It connects to your existing AdGuard Home server, where DNS filtering takes place. Your phone’s DNS settings stay unchanged.

> **Try it without a server**<br>
> Tap **Add instance**, enter `demo.demo.demo` as the host, leave the port at `3000` and use `demo` for both username and password. Tap **Save** to explore local sample data. Remove the demo instance before combining your own servers in Unified view.

### Connect your server

1. Open **Settings → Add instance** and give the server a name, such as `Home`.
2. Enter the **Host** and **Port** from the web interface. For `https://dns.example.org:8443`, use `dns.example.org` and `8443`, then turn on **Use HTTPS**. You can also enter an IPv4 or IPv6 address.
3. Enter your AdGuard Home **Username** and **Password** and tap **Save**. The app checks the connection and stores the password in Android secure storage.

Use HTTPS and keep **Verify TLS certificate** enabled. Disabling it lets the app accept an invalid certificate for that server.

**Can’t connect?** Open the same web address in your phone’s browser. Check the web port, which may differ from the app’s default of `3000`. If you use a reverse proxy, make sure it forwards requests to `/control/`.

## Using the client

- **Investigate a blocked site.** Search the query log by domain or client. Tap a request to see why it was blocked, the DNS answer and any matching rule.
- **Pause protection.** Tap the timer next to **Protection** to pause for 30 seconds, 5 minutes, 15 minutes or 1 hour. You can also pause until you resume manually.
- **Compare resolvers.** Scroll past the charts and top domains to see upstream response times and counts. In **DNS Diagnostics**, test inline upstream servers or clear the cache.
- **Customize filtering.** Manage blocklists, allowlists, custom rules and DNS rewrites. In **Clients**, adjust filtering, Safe Browsing, parental controls and Safe Search per device.
- **Schedule access.** In **Blocked Services**, select services and tap the calendar. The server allows access during the periods you set and blocks it the rest of the week.
- **Limit stored data.** In **Privacy & Retention**, anonymize client IPs, exclude domains and set separate retention periods for query logs and statistics.

The Material 3 interface uses Android’s dynamic colors where available. Choose light, dark or system mode in **Settings → App Theme**.

### Managing more than one server

Add a second instance, then tap the server name on the dashboard to switch servers or select **Unified**.

- The **dashboard** shows statistics for the shortest time range shared by the servers. The **query log** combines their requests. Both flag unavailable servers.
- **Protection switches** apply to all instances. If their settings differ, you can choose whether to enable or disable the feature across them.
- **Query log actions** apply only to the server that logged the request. To edit clients, filters or other server settings, select that server first.

## Contributing

[Report a bug](https://github.com/Medformatik/adguard_home_client/issues/new) with steps to reproduce it, the app and AdGuard Home versions, your Android version and whether you used Unified view. Remove credentials, private hostnames and client addresses from logs and screenshots.

### Build and test

The [Android release workflow](.github/workflows/release.yml) uses Flutter 3.50.1, Dart 3.14.0 and JDK 17. Install the Android SDK and connect an Android device to run the app.

```sh
git clone https://github.com/Medformatik/adguard_home_client.git
cd adguard_home_client
flutter pub get --enforce-lockfile
flutter run
```

Before submitting a pull request, run the formatter, analyzer and tests.

```sh
dart format lib test tool
flutter analyze
flutter test
```

For a local APK, run `flutter build apk --release`. Without `android/key.properties`, [Gradle](android/app/build.gradle.kts) uses the debug key even for a release build. Follow [Flutter’s signing guide](https://docs.flutter.dev/deployment/android#signing-the-app) for your own distribution builds. Keep signing keys and passwords out of Git.

<details>
<summary>Regenerate the API client</summary>

The generated client is checked in. After changing [the OpenAPI schema](assets/openapi.yaml) or [the generator configuration](swagger_parser.yaml), run these commands and include the updated files in your pull request.

```sh
dart run swagger_parser
dart run build_runner build
dart format lib/generated_api
```

</details>

See the [store artwork guide](tool/README.md) to recreate the screenshots and banners using demo data.

## License

[MIT](LICENSE) © Florian Rachmann. AdGuard Home Client is an unofficial project, independent of AdGuard.
