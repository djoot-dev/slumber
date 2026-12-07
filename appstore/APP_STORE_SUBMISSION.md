# App Store Submission Package — `slumber.`

Everything below is ready to copy and paste directly into **App Store Connect**. All character limits have been checked against Apple's limits.

---

## 1. App Information

| Field | Value | Limit / Notes |
| --- | --- | --- |
| **Name** | `slumber. - Baby Sleep Tracker` | 29 / 30 chars |
| **Subtitle** | `Night-Friendly Nap & Bedtime` | 28 / 30 chars |
| **Bundle ID** | `com.djoot-dev.slumber` | Matches Xcode target |
| **SKU** | `com.djoot-dev.slumber` | Any unique internal ID |
| **Primary Category** | `Health & Fitness` | Recommended (avoids Medical review) |
| **Secondary Category** | `Lifestyle` | Optional |
| **Age Rating** | `4+` | Answer "None" to all content questions |
| **Content Rights** | Does not contain third-party content | All assets & code are yours |

---

## 2. Version 1.0 Listing Copy

### Promotional Text *(165 / 170 chars — editable anytime without a new build)*

```text
Calm baby sleep tracking built for dark nurseries. One-tap logging, smart wake-window predictions, Live Activities, Widgets & multi-baby support—free & 100% private.
```

### Description *(~1,950 / 4,000 chars)*

```text
Calm, glare-free baby sleep tracking designed for dark nurseries.

At 3 a.m., the last thing you need is a blinding white screen, cluttered menus, or a paywall. slumber. is crafted in pure OLED black and warm amber so you can log naps and night sleep in one tap without waking your baby—or yourself.

ONE-TAP SLEEP TRACKING
• Start, pause, resume, and stop sleep sessions with a single tap.
• Easily edit start times, end times, or delete past entries anytime.
• See live session timers, today's total sleep, and recent sleep history at a glance.

SMART WAKE-WINDOW PREDICTIONS
• Add your baby's birth date for age-appropriate pediatric wake-window baselines.
• As you log sleep, slumber. blends age baselines with your baby's own recent patterns to predict the next nap or bedtime window.
• See expected wake times during active sleeps so you can plan your day.

TRENDS & 24-HOUR SLEEP RHYTHM
• View 7-day, 14-day, and 30-day averages and your baby's longest stretch.
• Inspect stacked daily Night vs. Day sleep bar charts.
• Spot bedtimes, wake-ups, and wake windows across days with the 24-Hour Sleep Rhythm chart—including projected upcoming sleep blocks.

EVERYWHERE ON YOUR iPHONE
• Live Activities & Dynamic Island: Glance at active or paused sleep timers right from your Lock Screen.
• Home Screen & Lock Screen Widgets: Check current sleep status and upcoming predictions without opening the app.
• Control Center Controls: Toggle or pause/resume sleep directly from Control Center.
• Siri, Spotlight & Action Button: Start or pause sleep hands-free using App Shortcuts.

BUILT FOR TWINS & SIBLINGS
• Track multiple babies side by side, each with their own profile, birth date, predictions, trends, and night-friendly OLED accent color.

FREE & 100% PRIVATE BY DESIGN
• Free with no ads, no subscriptions, and no in-app purchases.
• No account required. Zero analytics, zero tracking, and zero cloud servers—all sleep data stays strictly on your iPhone.
```

### Keywords *(98 / 100 chars — no spaces after commas, no repeats from Name/Subtitle)*

```text
newborn,infant,schedule,wake,window,log,timer,twins,widgets,live,activity,routine,dark,oled,charts
```

### URLs & Copyright

| Field | Value |
| --- | --- |
| **Support URL** | `https://djoot-dev.github.io/slumber/support.html` |
| **Marketing URL** | `https://djoot-dev.github.io/slumber/` |
| **Privacy Policy URL** | `https://djoot-dev.github.io/slumber/privacy.html` |
| **Copyright** | `2026 djoot-dev` |

---

## 3. App Privacy ("Nutrition Label")

Based on a full audit of the codebase (`slumber`, `SlumberWidgets`, `Shared`):
- **Does your app collect data?** → **No, we do not collect data from this app.**
- All baby profiles and sleep logs are stored solely on-device via SwiftData and App Group `UserDefaults` (`group.com.djoot-dev.slumber`). There are no network calls, analytics, crash reporters, or ad SDKs.
- `PrivacyInfo.xcprivacy` has been added to both `slumber/` and `SlumberWidgets/` declaring `NSPrivacyAccessedAPICategoryUserDefaults` (`CA92.1` and `1C8F.1`).

---

## 4. Pricing & Availability

- **Price:** Free (`$0.00`)
- **In-App Purchases:** None
- **Availability:** All countries/regions (or select specific territories)

---

## 5. App Review Information

- **Sign-in required:** Uncheck (no login required).
- **Notes for App Review:**

```text
slumber. is an offline, on-device baby sleep tracker with no account or network requirements.

Quick testing guide:
1. Tap "Start Sleep" on the home screen to begin an active sleep session (and trigger the Lock Screen / Dynamic Island Live Activity).
2. Tap "Pause" / "Wake Up" to pause or finish a session, or tap any entry under Recent History to edit/delete it.
3. Tap the Baby Profile pill (top-left) to set a name, OLED-safe color, birth date (for age-based wake-window predictions), or tap "Add Another Baby" to test multi-baby tracking.
4. Tap the Trends chart button (top-right) to view daily totals and the 24-hour sleep rhythm chart.
5. Home Screen/Lock Screen Widgets, Control Center controls (Toggle Sleep / Pause Sleep), and Siri/Shortcuts App Intents ("Start sleep in slumber.") are also included.
```

---

## 6. App Store Screenshots (`iPhone 6.9" Display`)

Upload these 5 opaque RGB PNGs (`1320 × 2868`, no alpha channel) in order under **Previews and Screenshots → iPhone 6.9" Display** (App Store Connect automatically scales them for 6.7" and 6.5" displays):

1. `appstore/framed/01-one-tap-tracking.png` — *Track every nap in one tap* (Active sleep timer + night-friendly OLED design)
2. `appstore/framed/02-smart-predictions.png` — *Know when the next sleep is coming* (Awake state + Learned wake-window prediction)
3. `appstore/framed/03-trends-rhythm.png` — *See sleep patterns at a glance* (7D/14D/30D Trends + Daily Sleep + 24-Hour Rhythm)
4. `appstore/framed/04-multi-baby.png` — *Track every baby side by side* (Multi-baby Maya & Leo cards with OLED-safe colors)
5. `appstore/framed/05-baby-profile.png` — *Tailored to your baby's age* (Baby Profile, color picker & birth date baseline)

> **Regenerating screenshots later:**
> 1. Build Debug for `iPhone 18 Pro Max` simulator, then run `bash appstore/capture_screenshots.sh`.
> 2. Edit headlines/subtitles in `appstore/frame_screenshots.swift` if desired, then run `swift appstore/frame_screenshots.swift appstore`.
> *(The demo data seeder in `slumber/ScreenshotMode.swift` is wrapped in `#if DEBUG` and never ships in Release/App Store builds.)*

---

## 7. Pre-Submission Checklist

- [ ] **Publish GitHub Pages:** Commit and push `docs/` to `main`, then in GitHub go to **Settings → Pages → Build and deployment → Source: Deploy from a branch → Branch: `main` / `/docs` → Save**. Verify all three URLs load:
  - `https://djoot-dev.github.io/slumber/`
  - `https://djoot-dev.github.io/slumber/support.html`
  - `https://djoot-dev.github.io/slumber/privacy.html`
- [ ] **Verify Deployment Target in Xcode:** `IPHONEOS_DEPLOYMENT_TARGET` is currently set to `27.0` in `project.pbxproj`. Confirm this matches the public iOS release you want to target (or lower it if you want to support older iOS versions).
- [ ] **Verify Signing & App Groups:** In Xcode, confirm both `slumber` and `SlumberWidgetsExtension` have valid Distribution signing and the `group.com.djoot-dev.slumber` App Group capability enabled for your Apple Developer team (`JK5LXSHG8Q`).
- [ ] **Archive & Upload Build:** In Xcode, select **Any iOS Device (arm64)** → **Product → Archive** → **Distribute App → App Store Connect → Upload**. (`ITSAppUsesNonExemptEncryption = NO` is already configured.)
- [ ] **Create App & Paste Metadata:** In App Store Connect, create the app for `com.djoot-dev.slumber`, paste the fields from Sections 1–5, upload the 5 framed screenshots from `appstore/framed/`, select the uploaded build, and click **Add for Review → Submit to App Review**.

---

## 8. Future Baby Sharing (iCloud / `CKShare`) Readiness

To avoid painful migrations when adding multi-caregiver baby sharing later:
- **Already done in v1.0:**
  - `Baby` and `TrackingEvent` satisfy Apple's CloudKit schema rules (inline default values on every non-optional attribute, optional to-many `Baby.events: [TrackingEvent]?`, explicit inverse relationships, and no `@Attribute(.unique)` constraints).
  - `SharedModelContainer` explicitly sets `cloudKitDatabase: .none` so adding iCloud entitlements later won't trigger unintended automatic sync before your `CKShare` flow is ready.
  - `docs/privacy.html` notes that any future optional family sharing will use Apple's iCloud (CloudKit) infrastructure, not third-party servers.
- **When you implement sharing in a future update:**
  - Enable **iCloud (CloudKit)** with container `iCloud.com.djoot-dev.slumber` and **Background Modes → Remote notifications** on both `slumber` and `SlumberWidgetsExtension`.
  - Add `CKSharingSupported = YES` to the main app's `Info.plist` so iOS can open shared baby invite links (`UICloudSharingController`).
  - Use `NSPersistentCloudKitContainer` (dual private + shared stores) or `CKSyncEngine` for per-baby `CKShare` zones (since SwiftData's built-in `.automatic` CloudKit mode currently syncs only the private database, not `CKShare` shared zones).
  - **App Store Connect Privacy Label:** Stays **"Data Not Collected"** as long as sharing uses Apple's private/shared CloudKit databases and you never access users' iCloud data.

