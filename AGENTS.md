# Project Guidelines

## Translations & Localization

- **Always update translations alongside code/UI changes**: Whenever you build a new feature or modify existing functionality that adds new user-facing text, updates existing text, or removes obsolete UI/copy (views, labels, buttons, alerts, widgets, notifications, App Intents/Shortcuts, etc.), update the localization files in the same change. Specifically:
  - **Add** complete translations for any new keys.
  - **Update** existing keys and all their translations whenever copy or format specifiers change.
  - **Remove** dead or unused keys from the catalogs when strings are deleted or replaced.
  Never leave localization updates or cleanup as a follow-up task.
- **Localization catalogs**:
  - `Shared/Localizable.xcstrings`: Primary string catalog for app and shared/widget targets.
  - `slumber/AppShortcuts.xcstrings`: String catalog for App Shortcuts / Siri phrases.
- **Supported languages**: Ensure every new or modified key has complete, accurate translations for all supported languages (`en` and `da`, with `en` as `sourceLanguage`), preserving format specifiers (e.g., `%@`, `%lld`) and any plural/device variations.
- **Use localizable APIs**: Use SwiftUI/Foundation localizable string APIs (such as `LocalizedStringKey` or `String(localized:)`) for user-facing strings rather than raw unlocalized strings.
- **Verify before finishing**: After editing user-facing copy, check the `.xcstrings` files to confirm no added or updated keys are missing translations in `da` or `en`.
