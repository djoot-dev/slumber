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

## 2. Version 1.1 Listing Copy

### What's New in This Version

```text
• Optional Quick Trackers: Log diapers, nursing, bottles, and pumping per baby with one tap—plus new Home Screen widgets and a Pumping Live Activity.
• Expanded Trends: View feeding and diaper trends alongside sleep, with optional feed markers on the 24-hour rhythm chart.
• Sleep Window Alerts: Opt-in, silent-by-default notifications when a nap or bedtime window opens, with a quick "Start Sleep" action.
• Resume Recent Sleep: Replaced sleep pause with a 60-minute "Resume last sleep" option that tracks awake gaps automatically.
• Danish Localization: Full Danish support across the app, widgets, Live Activities, and Siri Shortcuts.
• Improved iCloud Sharing: More reliable two-way sync, pull-to-refresh, and public link sharing for co-parents.
• Fixes & Polish: Live Lock Screen awake timer, smarter handling after 16+ hour tracking gaps, faster widget updates, and crash fixes.
```

### Promotional Text *(167 / 170 chars — editable anytime without a new build)*

```text
Calm baby sleep tracking for dark nurseries—with optional diaper, feeding & pumping trackers, smart wake-window alerts, Live Activities & Widgets. Free & 100% private.
```

### Description *(~2,360 / 4,000 chars)*

```text
Calm, glare-free baby sleep tracking designed for dark nurseries.

At 3 a.m., the last thing you need is a blinding white screen, cluttered menus, or a paywall. slumber. is crafted in pure OLED black and warm amber so you can log naps and night sleep in one tap without waking your baby—or yourself.

ONE-TAP SLEEP TRACKING
• Start and stop sleep sessions with a single tap, or resume a recently ended sleep within 60 minutes while tracking awake gaps automatically.
• Easily edit start times, end times, awake gaps, or delete past entries anytime.
• See live session timers, today's summary, and recent history at a glance.

OPTIONAL QUICK TRACKERS (ZERO CLUTTER)
• Keep it sleep-only, or enable Diapers, Nursing, Bottle, and Pumping per baby.
• Log wet/dirty diapers, nursing side, or bottle amounts in one tap—and track active pumping sessions with draggable L/R volume bottles.

SMART WAKE-WINDOW PREDICTIONS & ALERTS
• Add your baby's birth date for age-appropriate pediatric wake-window baselines that adapt to your baby's own recent patterns.
• Opt in to silent-by-default notifications when a predicted nap or bedtime window opens, with a one-tap "Start Sleep" action.

TRENDS & 24-HOUR RHYTHM
• View 7-, 14-, and 30-day averages, longest stretches, and stacked daily Night vs. Day sleep charts.
• Spot patterns with the 24-Hour Sleep Rhythm chart—including projected sleep blocks and optional feed markers.
• Unlock Feeding and Diaper trend tabs automatically when those trackers are enabled.

EVERYWHERE ON YOUR iPHONE
• Live Activities & Dynamic Island: Glance at active sleep or pumping timers right from your Lock Screen.
• Home Screen & Lock Screen Widgets: Check live sleep status, predictions, and log quick trackers without opening the app.
• Control Center & Shortcuts: Toggle sleep directly from Control Center, Siri, Spotlight, or the Action Button.

BUILT FOR TWINS, SIBLINGS & CO-PARENTS
• Track multiple babies side by side, each with their own profile, trackers, predictions, trends, and OLED accent color.
• Sync privately across your devices with Apple iCloud and share a baby profile with a co-parent or caregiver via iCloud Sharing.

FREE & 100% PRIVATE BY DESIGN
• Free with no ads, no subscriptions, and no in-app purchases.
• No account required. Zero analytics, zero tracking, and zero developer servers—your data stays on your iPhone and syncs privately through your personal Apple iCloud account.
```

### Keywords *(97 / 100 chars — no spaces after commas, no repeats from Name/Subtitle)*

```text
newborn,infant,schedule,wake,window,diaper,feeding,nursing,pumping,bottle,twins,widgets,dark,oled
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
- All baby profiles and sleep logs are stored locally on-device via SwiftData and App Group `UserDefaults` (`group.com.djoot-dev.slumber`), and optionally synced/shared privately through the user's own Apple iCloud (CloudKit) account (`iCloud.com.djoot-dev.slumber`). There are no developer servers, third-party APIs, analytics, crash reporters, or ad SDKs.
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
slumber. is a baby sleep tracker (with optional diaper, nursing, bottle, and pumping quick trackers) that works completely offline on-device with no account or login required, plus optional private Apple iCloud (CloudKit) syncing and caregiver sharing.

Quick testing guide:
1. Tap "Start Sleep" on the home screen to begin an active sleep session (and trigger the Lock Screen / Dynamic Island Live Activity).
2. Tap "Wake Up" to finish a session (or tap "Resume last sleep" within 60 minutes to continue it), or tap any entry under Recent History to edit/delete it.
3. Tap the Baby Profile pill (top-left) to set a name, OLED-safe color, birth date (for age-based wake-window predictions), enable optional quick trackers (Diapers, Nursing, Bottle, Pumping) or Sleep Window Alerts, tap "Add Another Baby" to test multi-baby tracking, or use the iCloud Sharing card (when signed in to iCloud) to share with a caregiver via Apple's native share sheet.
4. Tap the Trends chart button (top-right) to view 7/14/30-day averages, daily sleep totals, the 24-hour sleep rhythm chart, and Feeding/Diaper trend tabs when enabled.
5. Home Screen/Lock Screen Widgets (Sleep Tracker & Quick Log), Pumping Live Activity, Control Center controls (Toggle Sleep), and Siri/Shortcuts App Intents ("Start sleep in slumber.") are also included.
```

### Guideline 2.1 Resolution Center Response (if requested)

If App Review asks for the Guideline 2.1 questionnaire + physical-device screen recording:

- **Screen Recording Checklist (physical iPhone on latest iOS, ~60–90s):**
  1. Start on the Home Screen and tap the `slumber.` icon to launch the app.
  2. Tap **Start Sleep** → **Wake Up** → **Resume last sleep** → **Wake Up**.
  3. Tap a session in **Recent History** to show editing/deleting.
  4. Tap the **Baby Profile** button (top-left) → set name/color/birth date → toggle optional quick trackers → show the **iCloud Sharing** card → tap **Add Another Baby** and save to show multi-baby cards.
  5. Tap the **Trends** chart button (top-right) to show 7D/14D/30D stats, Daily Sleep, and 24-Hour Rhythm.
  6. *(Optional)* Briefly show the Lock Screen Live Activity or Home Screen Widget.

- **Written Answers (Items 1–7):**

```text
Hi App Review team,

Thanks for taking a look at slumber. I've attached a screen recording from my iPhone running the latest iOS, and answered each of your questions below:

1. Screen recording
The attached video starts from launching slumber. on the Home Screen and walks through starting, stopping, and resuming a sleep session, editing a past entry, updating the baby profile (name, color, birth date, optional quick trackers), adding a second baby, opening the iCloud sharing sheet, and checking the Trends charts.
The app has no accounts/login, no public user-generated content, and no paid features or subscriptions, so those flows don't apply.

2. Purpose and target audience
slumber. is a simple baby sleep tracker (with optional diaper, nursing, bottle, and pumping quick trackers) made for parents and caregivers of newborns, infants, and toddlers (including twins or multiple kids). I built it because most baby trackers are bright, cluttered, or push subscriptions when you're just trying to log a nap at 3 a.m. It uses a dark OLED interface so it won't light up a dark nursery, lets you log sleep with one tap, estimates the next nap or bedtime from the baby's age and recent sleep history, sends optional silent sleep-window alerts, and shows daily totals and a 24-hour sleep rhythm chart. It also includes Live Activities, Widgets, Control Center controls, and Siri/App Shortcuts.

3. Setup and how to access main features
No account, login credentials, or sample files are needed. Everything works right after opening the app:
- Home screen: Tap "Start Sleep" to start a session (this also starts the Live Activity). Tap "Wake Up" to finish it, or "Resume last sleep" within 60 minutes to continue. Tap any row under Recent History to edit or delete it.
- Baby profile, quick trackers & sharing: Tap the baby profile button in the top-left corner to set a name, accent color, and birth date (for age-based predictions), enable optional Diaper/Nursing/Bottle/Pumping trackers or Sleep Window Alerts, add another baby, or share a baby's log with a partner/caregiver via iCloud (when signed into iCloud).
- Trends: Tap the chart icon in the top-right corner for 7-, 14-, and 30-day averages, daily sleep bars, the 24-hour rhythm chart, and Feeding/Diaper trends when enabled.
- Widgets, Control Center & Shortcuts: You can add the slumber. Sleep Tracker or Quick Log widgets to the Home/Lock Screen, add the Toggle Sleep control in Control Center, or run the shortcuts via Siri/Spotlight.

4. External services and platforms
There are no third-party servers, APIs, analytics, ad SDKs, AI services, or payment processors. The only service used is Apple's iCloud (CloudKit) for optional syncing across a user's own devices and private invite-only sharing with a co-parent or caregiver. Everything else runs locally on the device using SwiftData.

5. Regional differences
None. The app works the same in all regions.

6. Regulated industry or third-party material
None. slumber. is just a personal sleep log and wake-window estimator for parents, not a medical app or medical device, and it doesn't connect to any medical hardware or provide medical advice. All code and assets are my own.

7. In-App Purchases
None. The app is completely free with no In-App Purchases or subscriptions.

Let me know if you need anything else!
```

---

## 6. App Store Screenshots

Upload opaque RGB PNGs (no alpha channel) matching Apple's Dynamic Island display slots:
- **iPhone with Dynamic Island (medium display — required):** upload the 6 files from `appstore/framed-1206x2622/` (`1206 × 2622`)
- **iPhone with Dynamic Island (large display — optional):** upload the 6 files from `appstore/framed/` (`1320 × 2868`)

1. `appstore/framed/01-one-tap-tracking.png` — *Track every nap in one tap* (Active sleep timer + night-friendly OLED design)
2. `appstore/framed/02-smart-predictions.png` — *Know when the next sleep is coming* (Awake state + Learned wake-window prediction & alert bell)
3. `appstore/framed/03-quick-trackers.png` — *Diapers, feeds & pumping in one tap* (Opt-in quick trackers + Today's Summary)
4. `appstore/framed/04-trends-rhythm.png` — *See sleep & feed patterns at a glance* (Sleep/Feeding/Diaper tabs + Daily Sleep + 24-Hour Rhythm with feed dots)
5. `appstore/framed/05-multi-baby.png` — *Track every baby side by side* (Multi-baby Maya & Leo cards with OLED-safe colors)
6. `appstore/framed/06-baby-profile.png` — *Tailored to your baby's age* (Baby Profile, color picker & birth date baseline)

Creative banners (`appstore/creative/`):
- `appstore/creative/product-page-header-3840x1646.png`
- `appstore/creative/search-results-3840x2560.png`

> **Regenerating screenshots later:**
> 1. Build Debug for `iPhone 18 Pro Max` simulator, then run `bash appstore/capture_screenshots.sh`.
> 2. Edit headlines/subtitles in `appstore/frame_screenshots.swift` if desired, then run `swift appstore/frame_screenshots.swift appstore && swift appstore/generate_creative_assets.swift appstore`.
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

## 8. iCloud Sync & Caregiver Sharing (CloudKit / `CKShare`)

Implemented in v1.0:
- `CloudKitSyncManager` manages two-way sync across private and shared CloudKit databases (`iCloud.com.djoot-dev.slumber`) using `CKSyncEngine`, while keeping SwiftData in the App Group SQLite store (`group.com.djoot-dev.slumber`) as the local source of truth.
- `CloudSharingSheet` wraps `UICloudSharingController` for zone-wide per-baby `CKShare` invites so co-parents and caregivers can share a baby's profile and sleep history privately.
- `CKSharingSupported = YES` and `UIBackgroundModes = ["remote-notification"]` are configured in `slumber/Info.plist`, and iCloud (CloudKit) entitlements are enabled in `slumber/slumber.entitlements`.
- **App Store Connect Privacy Label:** Stays **"Data Not Collected"** because all syncing and sharing runs exclusively through the user's private/shared Apple iCloud databases with no developer access.

