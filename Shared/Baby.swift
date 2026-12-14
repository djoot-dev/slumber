import Foundation
import SwiftData
import SwiftUI

/// Night-friendly, OLED-safe accent colors for distinguishing babies at a glance.
enum BabyColor: String, CaseIterable, Codable, Sendable, Identifiable {
    case amber
    case sky
    case sage
    case coral
    case rose
    case lavender

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .amber: String(localized: "Amber")
        case .sky: String(localized: "Twilight")
        case .sage: String(localized: "Sage")
        case .coral: String(localized: "Coral")
        case .rose: String(localized: "Rose")
        case .lavender: String(localized: "Lavender")
        }
    }

    var color: Color {
        switch self {
        case .amber: Color(red: 0.961, green: 0.620, blue: 0.043)    // #F59E0B
        case .sky: Color(red: 0.376, green: 0.647, blue: 0.980)      // #60A5FA
        case .sage: Color(red: 0.369, green: 0.729, blue: 0.549)     // #5EBA8C
        case .coral: Color(red: 0.976, green: 0.451, blue: 0.357)    // #F9735B
        case .rose: Color(red: 0.925, green: 0.420, blue: 0.565)     // #EC6B90
        case .lavender: Color(red: 0.655, green: 0.545, blue: 0.980) // #A78BFA
        }
    }

    var tint: Color {
        color.opacity(0.14)
    }

    var border: Color {
        color.opacity(0.32)
    }

    static func from(token: String) -> BabyColor {
        BabyColor(rawValue: token) ?? .amber
    }

    static func suggested(forIndex index: Int) -> BabyColor {
        let palette = allCases
        return palette[abs(index) % palette.count]
    }
}

/// A baby profile stored in SwiftData so both the app and widgets share names, birth dates, and colors.
/// All non-optional attributes have default values and relationships are optional for future CloudKit sharing (`CKShare`) compatibility.
@Model
final class Baby {
    var id: UUID = UUID()
    var name: String = ""
    var birthDate: Date?
    var colorToken: String = BabyColor.amber.rawValue
    var sortOrder: Int = 0
    var createdAt: Date = Date()
    var trackDiapers: Bool = false
    var trackPumping: Bool = false
    var trackNursing: Bool = false
    var trackBottle: Bool = false

    @Relationship(deleteRule: .cascade, inverse: \TrackingEvent.baby)
    var events: [TrackingEvent]? = []

    // MARK: - CloudKit Sync Metadata

    var cloudZoneName: String = ""
    var cloudZoneOwnerName: String? = nil
    var isSharedWithOthers: Bool = false
    var isOwnedByCurrentUser: Bool = true
    var cloudSystemFields: Data? = nil
    var updatedAt: Date = Date()
    var needsCloudSync: Bool = true

    var resolvedCloudZoneName: String {
        cloudZoneName.isEmpty ? "baby-\(id.uuidString)" : cloudZoneName
    }

    var cloudRecordName: String {
        "baby-\(id.uuidString)"
    }

    var isShared: Bool {
        isSharedWithOthers || !isOwnedByCurrentUser
    }

    /// True when this is an auto-created empty placeholder baby that can be replaced
    /// cleanly when the user accepts an incoming shared baby on first launch.
    var isUntouchedPlaceholder: Bool {
        !hasName && birthDate == nil && (events ?? []).isEmpty && isOwnedByCurrentUser && !isSharedWithOthers
    }

    var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var hasName: Bool {
        !trimmedName.isEmpty
    }

    var accentColor: BabyColor {
        BabyColor.from(token: colorToken)
    }

    var hasQuickTrackers: Bool {
        trackDiapers || trackPumping || trackNursing || trackBottle
    }

    func displayName(fallbackIndex: Int? = nil) -> String {
        if hasName {
            return trimmedName
        }
        if let fallbackIndex {
            return String(localized: "Baby \(fallbackIndex + 1)")
        }
        return String(localized: "Baby")
    }

    init(
        id: UUID = UUID(),
        name: String = "",
        birthDate: Date? = nil,
        colorToken: String = BabyColor.amber.rawValue,
        sortOrder: Int = 0,
        createdAt: Date = Date(),
        trackDiapers: Bool = false,
        trackPumping: Bool = false,
        trackNursing: Bool = false,
        trackBottle: Bool = false,
        cloudZoneName: String? = nil,
        cloudZoneOwnerName: String? = nil,
        isSharedWithOthers: Bool = false,
        isOwnedByCurrentUser: Bool = true,
        cloudSystemFields: Data? = nil,
        updatedAt: Date = Date(),
        needsCloudSync: Bool = true
    ) {
        self.id = id
        self.name = name
        self.birthDate = birthDate
        self.colorToken = colorToken
        self.sortOrder = sortOrder
        self.createdAt = createdAt
        self.trackDiapers = trackDiapers
        self.trackPumping = trackPumping
        self.trackNursing = trackNursing
        self.trackBottle = trackBottle
        self.cloudZoneName = cloudZoneName ?? "baby-\(id.uuidString)"
        self.cloudZoneOwnerName = cloudZoneOwnerName
        self.isSharedWithOthers = isSharedWithOthers
        self.isOwnedByCurrentUser = isOwnedByCurrentUser
        self.cloudSystemFields = cloudSystemFields
        self.updatedAt = updatedAt
        self.needsCloudSync = needsCloudSync
    }
}
