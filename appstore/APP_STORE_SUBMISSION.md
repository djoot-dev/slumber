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

BUILT FOR TWINS, SIBLINGS & CO-PARENTS
• Track multiple babies side by side, each with their own profile, birth date, predictions, trends, and night-friendly OLED accent color.
• Sync privately across your devices with Apple iCloud, and optionally share a baby profile with a co-parent or caregiver via iCloud Sharing.

FREE & 100% PRIVATE BY DESIGN
• Free with no ads, no subscriptions, and no in-app purchases.
• No account required. Zero analytics, zero tracking, and zero developer servers—your sleep data stays on your iPhone and syncs privately through your personal Apple iCloud account.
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
slumber. is a baby sleep tracker that works completely offline on-device with no account or login required, plus optional private Apple iCloud (CloudKit) syncing and invite-only caregiver sharing.

Quick testing guide:
1. Tap "Start Sleep" on the home screen to begin an active sleep session (and trigger the Lock Screen / Dynamic Island Live Activity).
2. Tap "Pause" / "Resume" / "Wake Up" to pause, continue, or finish a session, or tap any entry under Recent History to edit/delete it.
3. Tap the Baby Profile pill (top-left) to set a name, OLED-safe color, birth date (for age-based wake-window predictions), tap "Add Another Baby" to test multi-baby tracking, or use the iCloud Sharing card (when signed in to iCloud) to invite a caregiver via Apple's native share sheet.
4. Tap the Trends chart button (top-right) to view 7/14/30-day averages, daily sleep totals, and the 24-hour sleep rhythm chart.
5. Home Screen/Lock Screen Widgets, Control Center controls (Toggle Sleep / Pause Sleep), and Siri/Shortcuts App Intents ("Start sleep in slumber.") are also included.
```

### Guideline 2.1 Resolution Center Response (if requested)

If App Review asks for the Guideline 2.1 questionnaire + physical-device screen recording:

- **Screen Recording Checklist (physical iPhone on latest iOS, ~60–90s):**
  1. Start on the Home Screen and tap the `slumber.` icon to launch the app.
  2. Tap **Start Sleep** → **Pause** → **Resume** → **Wake Up**.
  3. Tap a session in **Recent History** to show editing/deleting.
  4. Tap the **Baby Profile** button (top-left) → set name/color/birth date → show the **iCloud Sharing** card → tap **Add Another Baby** and save to show multi-baby cards.
  5. Tap the **Trends** chart button (top-right) to show 7D/14D/30D stats, Daily Sleep, and 24-Hour Rhythm.
  6. *(Optional)* Briefly show the Lock Screen Live Activity or Home Screen Widget.

- **Written Answers (Items 1–7):**

```text
Hi App Review team,

Thanks for taking a look at slumber. I've attached a screen recording from my iPhone running the latest iOS, and answered each of your questions below:

1. Screen recording
The attached video starts from launching slumber. on the Home Screen and walks through starting, pausing, resuming, and ending a sleep session, editing a past entry, updating the baby profile (name, color, birth date), adding a second baby, opening the iCloud sharing sheet, and checking the Trends charts.
The app has no accounts/login, no public user-generated content, and no paid features or subscriptions, so those flows don't apply.

2. Purpose and target audience
slumber. is a simple baby sleep tracker made for parents and caregivers of newborns, infants, and toddlers (including twins or multiple kids). I built it because most baby trackers are bright, cluttered, or push subscriptions when you're just trying to log a nap at 3 a.m. It uses a dark OLED interface so it won't light up a dark nursery, lets you log sleep with one tap, estimates the next nap or bedtime from the baby's age and recent sleep history, and shows daily totals and a 24-hour sleep rhythm chart. It also includes Live Activities, Widgets, Control Center controls, and Siri/App Shortcuts.

3. Setup and how to access main features
No account, login credentials, or sample files are needed. Everything works right after opening the app:
- Home screen: Tap "Start Sleep" to start a session (this also starts the Live Activity). Tap "Pause", "Resume", or "Wake Up" to update or finish it. Tap any row under Recent History to edit or delete it.
- Baby profile & sharing: Tap the baby profile button in the top-left corner to set a name, accent color, and birth date (for age-based predictions), add another baby, or share a baby's log with a partner/caregiver via iCloud (when signed into iCloud).
- Trends: Tap the chart icon in the top-right corner for 7-, 14-, and 30-day averages, daily sleep bars, and the 24-hour rhythm chart.
- Widgets, Control Center & Shortcuts: You can add the slumber. widget to the Home/Lock Screen, add the Toggle/Pause Sleep controls in Control Center, or run the shortcuts via Siri/Spotlight.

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

## 8. iCloud Sync & Caregiver Sharing (CloudKit / `CKShare`)

Implemented in v1.0:
- `CloudKitSyncManager` manages two-way sync across private and shared CloudKit databases (`iCloud.com.djoot-dev.slumber`) using `CKSyncEngine`, while keeping SwiftData in the App Group SQLite store (`group.com.djoot-dev.slumber`) as the local source of truth.
- `CloudSharingSheet` wraps `UICloudSharingController` for zone-wide per-baby `CKShare` invites so co-parents and caregivers can share a baby's profile and sleep history privately.
- `CKSharingSupported = YES` and `UIBackgroundModes = ["remote-notification"]` are configured in `slumber/Info.plist`, and iCloud (CloudKit) entitlements are enabled in `slumber/slumber.entitlements`.
- **App Store Connect Privacy Label:** Stays **"Data Not Collected"** because all syncing and sharing runs exclusively through the user's private/shared Apple iCloud databases with no developer access.

