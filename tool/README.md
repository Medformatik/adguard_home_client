# Store artwork

The [Play assets](../assets/images/play-store) are ready to upload. Use the existing `app_icon.png` for the icon and `banner.png` for the feature graphic. In the [main store listing](https://support.google.com/googleplay/android-developer/answer/9866151?hl=en), upload each screenshot folder to its matching device type in filename order. The [README header](../assets/images/readme.png) is for GitHub only.

| Folder | Images | Size |
| --- | ---: | --- |
| [Phone](../assets/images/play-store/screenshots/phone) | 8 | 1080 × 1920 |
| [7-inch tablet](../assets/images/play-store/screenshots/tablet-7) | 4 | 1296 × 2304 |
| [10-inch tablet](../assets/images/play-store/screenshots/tablet-10) | 4 | 1566 × 2784 |

## Rebuild

From the repository root, use the [project Flutter SDK](../README.md#build-and-test), Node.js 22 or later, npm and Google Chrome. The extra packages live under the ignored `build/` directory. They are only needed to render the artwork.

```sh
flutter pub get --enforce-lockfile
flutter test --no-pub -j 1 tool/capture_store.dart
npm install --prefix build/store --no-save --ignore-scripts playwright-core@1.66.0 @fontsource-variable/outfit@5.3.1
node tool/render_store.cjs
```

[The capture test](capture_store.dart) renders the app’s Android widgets with in-memory demo data, fixed query times and Flutter’s bundled fonts. It needs no emulator, server or credentials. It disables Android dynamic colors so the screenshots use the [app’s fallback Material seed](../lib/app.dart) in both light and dark mode. The last three 10-inch views use larger Android text.

The phone captures leave 24 pixels above the toolbar for the rounded frame. If you change the corner radius, check the toolbar buttons and the bottom row on every phone slide. Adjust the capture density to fit complete rows.

[The HTML template](play_store_screenshots.html) contains the headlines, colors and SVG illustrations. Open it locally after the first three commands. Append `?slide=2` through `?slide=8`, `?slide=banner` or `?slide=readme` to preview a different image. The display face is [Outfit](https://fontsource.org/fonts/outfit) under the SIL Open Font License.

[The exporter](render_store.cjs) uses Chrome offline and checks the title width, source dimensions and PNG format before writing the images. Tablet screenshots show the app without captions. Inspect the results at thumbnail size and full resolution before uploading. Neither release workflow updates the store artwork.

## Suggested alt text

For the feature graphic, use “AdGuard Home Client with a shield protecting a home DNS server.”

| Phone | Description |
| --- | --- |
| 01 | Dashboard with protection switches and a chart of DNS queries over 90 days. |
| 02 | Query log in dark mode with allowed and blocked domains, client addresses and response times. |
| 03 | Server switcher listing Home, Office, Studio and the combined Unified view. |
| 04 | Pause protection for 30 seconds, 5 minutes, 15 minutes, an hour or until manually resumed. |
| 05 | A tablet with its own filtering rules and a work laptop using global settings. |
| 06 | Filters screen with enabled and disabled blocklists, rule counts and an Add Blocklist button. |
| 07 | Searchable services with blocking enabled for TikTok and Instagram. |
| 08 | Privacy settings with separate retention periods for the query log and statistics. |

| Tablet | Description |
| --- | --- |
| 01 | Protection controls and charts for DNS queries, blocked requests and security threats. |
| 02 | Searchable DNS query history with filters for allowed, blocked and rewritten requests. |
| 03 | DNS diagnostics listing resolvers, cache settings and actions to test upstreams or clear the cache. |
| 04 on 7-inch | List of services with individual blocking switches and a calendar for scheduling access. |
| 04 on 10-inch | Weekly schedule allowing selected services from 09:00 to 17:00 on weekdays and blocking them on weekends. |
