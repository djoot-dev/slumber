#if DEBUG
import Foundation
import SwiftData
import SwiftUI

enum ScreenshotScreen: String {
    case homeSleeping = "home-sleeping"
    case homeAwake = "home-awake"
    case quickTrackers = "quick-trackers"
    case trends = "trends"
    case multiBaby = "multi-baby"
    case profile = "profile"

    static var current: ScreenshotScreen? {
        if let env = ProcessInfo.processInfo.environment["SCREENSHOT_SCREEN"],
           let screen = ScreenshotScreen(rawValue: env) {
            return screen
        }
        let args = ProcessInfo.processInfo.arguments
        guard let idx = args.firstIndex(of: "-screenshot-screen"),
              idx + 1 < args.count else {
            return nil
        }
        return ScreenshotScreen(rawValue: args[idx + 1])
    }
}

@MainActor
enum ScreenshotDataSeeder {
    static func makeContainer(for screen: ScreenshotScreen) -> ModelContainer {
        let schema = Schema([Baby.self, TrackingEvent.self])
        let config = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: true,
            cloudKitDatabase: .none
        )
        let container: ModelContainer
        do {
            container = try ModelContainer(for: schema, configurations: [config])
        } catch {
            fatalError("Failed to create screenshot ModelContainer: \(error)")
        }

        let context = container.mainContext
        let calendar = Calendar.current
        let now = Date()

        let mayaBirthDate = calendar.date(byAdding: .day, value: -158, to: now) // ~5 months
        let maya = Baby(
            name: "Maya",
            birthDate: mayaBirthDate,
            colorToken: BabyColor.amber.rawValue,
            sortOrder: 0,
            createdAt: now.addingTimeInterval(-86_400 * 30)
        )
        if screen == .quickTrackers || screen == .trends {
            maya.trackDiapers = true
            maya.trackNursing = true
            maya.trackBottle = true
            maya.trackPumping = true
        }
        context.insert(maya)

        // Seed 7 days of realistic infant sleep for Maya
        seedInfantHistory(for: maya, in: context, calendar: calendar, now: now, isAwakeMode: screen == .homeAwake || screen == .quickTrackers)

        if screen == .quickTrackers || screen == .trends {
            seedQuickTrackerHistory(for: maya, in: context, calendar: calendar, now: now)
        }

        if screen == .homeSleeping || screen == .multiBaby {
            // Active sleep session (42m 18s ago)
            let activeSleep = TrackingEvent(
                type: .sleep,
                startTime: now.addingTimeInterval(-(42 * 60 + 18)),
                endTime: nil,
                baby: maya
            )
            context.insert(activeSleep)
        }

        if screen == .multiBaby {
            let leoBirthDate = calendar.date(byAdding: .day, value: -490, to: now) // ~1 yr 4 mo
            let leo = Baby(
                name: "Leo",
                birthDate: leoBirthDate,
                colorToken: BabyColor.sky.rawValue,
                sortOrder: 1,
                createdAt: now.addingTimeInterval(-86_400 * 29)
            )
            context.insert(leo)
            seedToddlerHistory(for: leo, in: context, calendar: calendar, now: now)
        }

        try? context.save()
        return container
    }

    private static func seedInfantHistory(
        for baby: Baby,
        in context: ModelContext,
        calendar: Calendar,
        now: Date,
        isAwakeMode: Bool
    ) {
        let startOfToday = calendar.startOfDay(for: now)

        // Small organic variations per day (in minutes)
        let bedtimeJitter = [-15, 10, -5, 20, -10, 5, 0]
        let napJitter = [10, -8, 15, -12, 5, -5, 0]

        for dayOffset in (1...7).reversed() {
            guard let day = calendar.date(byAdding: .day, value: -dayOffset, to: startOfToday),
                  let nextDay = calendar.date(byAdding: .day, value: 1, to: day) else { continue }

            let bJit = bedtimeJitter[(dayOffset - 1) % bedtimeJitter.count]
            let nJit = napJitter[(dayOffset - 1) % napJitter.count]

            // Night sleep: ~19:30 to ~06:40 next morning
            if let start = calendar.date(bySettingHour: 19, minute: 30, second: 0, of: day)?.addingTimeInterval(Double(bJit * 60)),
               let end = calendar.date(bySettingHour: 6, minute: 40, second: 0, of: nextDay)?.addingTimeInterval(Double(nJit * 60)),
               end < now {
                context.insert(TrackingEvent(type: .sleep, startTime: start, endTime: end, baby: baby))
            }

            // Morning nap: ~09:05 to ~10:25
            if let start = calendar.date(bySettingHour: 9, minute: 5, second: 0, of: day)?.addingTimeInterval(Double(nJit * 60)) {
                let end = start.addingTimeInterval(Double((78 + bJit / 2) * 60))
                if end < now {
                    context.insert(TrackingEvent(type: .sleep, startTime: start, endTime: end, baby: baby))
                }
            }

            // Midday nap: ~12:45 to ~14:15
            if let start = calendar.date(bySettingHour: 12, minute: 45, second: 0, of: day)?.addingTimeInterval(Double(bJit * 60)) {
                let end = start.addingTimeInterval(Double((88 + nJit) * 60))
                if end < now {
                    context.insert(TrackingEvent(type: .sleep, startTime: start, endTime: end, baby: baby))
                }
            }

            // Late afternoon catnap: ~16:30 to ~17:15
            if let start = calendar.date(bySettingHour: 16, minute: 30, second: 0, of: day)?.addingTimeInterval(Double(nJit * 60)) {
                let end = start.addingTimeInterval(Double((45 - bJit / 3) * 60))
                if end < now {
                    context.insert(TrackingEvent(type: .sleep, startTime: start, endTime: end, baby: baby))
                }
            }
        }

        // Today's completed naps
        if isAwakeMode {
            // Ensure a recent nap ended ~1h 35m ago so the Next Sleep prediction card is prominent
            let recentEnd = now.addingTimeInterval(-95 * 60)
            let recentStart = recentEnd.addingTimeInterval(-52 * 60)
            context.insert(TrackingEvent(type: .sleep, startTime: recentStart, endTime: recentEnd, baby: baby))

            let earlierEnd = recentStart.addingTimeInterval(-135 * 60)
            let earlierStart = earlierEnd.addingTimeInterval(-82 * 60)
            if earlierStart > startOfToday {
                context.insert(TrackingEvent(type: .sleep, startTime: earlierStart, endTime: earlierEnd, baby: baby))
            }
        } else {
            // Normal daytime naps earlier today
            let napWindows: [(Int, Int, Int)] = [
                (9, 10, 76),
                (12, 40, 88),
                (16, 25, 44)
            ]
            for (h, m, durMin) in napWindows {
                if let start = calendar.date(bySettingHour: h, minute: m, second: 0, of: startOfToday),
                   let end = calendar.date(byAdding: .minute, value: durMin, to: start),
                   end < now.addingTimeInterval(-45 * 60) {
                    context.insert(TrackingEvent(type: .sleep, startTime: start, endTime: end, baby: baby))
                }
            }
        }
    }

    private static func seedQuickTrackerHistory(
        for baby: Baby,
        in context: ModelContext,
        calendar: Calendar,
        now: Date
    ) {
        let startOfToday = calendar.startOfDay(for: now)

        // Seed 7 days of diapers, nursing, bottles, and pumping for Trends
        for dayOffset in (1...7).reversed() {
            guard let day = calendar.date(byAdding: .day, value: -dayOffset, to: startOfToday) else { continue }

            let diaperHours: [(Int, DiaperKind)] = [
                (7, .wet), (10, .both), (13, .wet), (16, .wet), (19, .dirty), (22, .wet)
            ]
            for (h, kind) in diaperHours {
                if let t = calendar.date(bySettingHour: h, minute: 15, second: 0, of: day), t < now {
                    let event = TrackingEvent(type: .diaper, startTime: t, endTime: t, baby: baby)
                    event.diaperKind = kind
                    context.insert(event)
                }
            }

            let nursingHours: [(Int, NursingSide)] = [
                (7, .left), (11, .right), (15, .left), (19, .both)
            ]
            for (h, side) in nursingHours {
                if let t = calendar.date(bySettingHour: h, minute: 0, second: 0, of: day), t < now {
                    let event = TrackingEvent(type: .nursing, startTime: t, endTime: t, baby: baby)
                    event.nursingSide = side
                    context.insert(event)
                }
            }

            let bottleHours: [(Int, Int)] = [(9, 120), (13, 150), (18, 140)]
            for (h, ml) in bottleHours {
                if let t = calendar.date(bySettingHour: h, minute: 30, second: 0, of: day), t < now {
                    let event = TrackingEvent(type: .bottle, startTime: t, endTime: t, baby: baby)
                    event.bottleMl = ml
                    context.insert(event)
                }
            }

            let pumpHours: [(Int, Int, Int)] = [(8, 65, 55), (21, 75, 65)]
            for (h, leftMl, rightMl) in pumpHours {
                if let t = calendar.date(bySettingHour: h, minute: 20, second: 0, of: day), t < now {
                    let event = TrackingEvent(type: .pump, startTime: t, endTime: t.addingTimeInterval(15 * 60), baby: baby)
                    event.pumpLeftMl = leftMl
                    event.pumpRightMl = rightMl
                    context.insert(event)
                }
            }
        }

        // Today's recent quick-tracker events so hero card headers and Today's Summary look rich
        let recentDiaper = TrackingEvent(type: .diaper, startTime: now.addingTimeInterval(-38 * 60), endTime: now.addingTimeInterval(-38 * 60), baby: baby)
        recentDiaper.diaperKind = .wet
        context.insert(recentDiaper)

        let earlierDiaper = TrackingEvent(type: .diaper, startTime: now.addingTimeInterval(-175 * 60), endTime: now.addingTimeInterval(-175 * 60), baby: baby)
        earlierDiaper.diaperKind = .both
        context.insert(earlierDiaper)

        let recentNursing = TrackingEvent(type: .nursing, startTime: now.addingTimeInterval(-64 * 60), endTime: now.addingTimeInterval(-64 * 60), baby: baby)
        recentNursing.nursingSide = .left
        context.insert(recentNursing)

        let recentBottle = TrackingEvent(type: .bottle, startTime: now.addingTimeInterval(-150 * 60), endTime: now.addingTimeInterval(-150 * 60), baby: baby)
        recentBottle.bottleMl = 150
        context.insert(recentBottle)

        let recentPump = TrackingEvent(type: .pump, startTime: now.addingTimeInterval(-210 * 60), endTime: now.addingTimeInterval(-195 * 60), baby: baby)
        recentPump.pumpLeftMl = 70
        recentPump.pumpRightMl = 60
        context.insert(recentPump)
    }

    private static func seedToddlerHistory(
        for baby: Baby,
        in context: ModelContext,
        calendar: Calendar,
        now: Date
    ) {
        let startOfToday = calendar.startOfDay(for: now)

        for dayOffset in (1...5).reversed() {
            guard let day = calendar.date(byAdding: .day, value: -dayOffset, to: startOfToday),
                  let nextDay = calendar.date(byAdding: .day, value: 1, to: day) else { continue }

            // Night sleep: 20:00 -> 07:00
            if let start = calendar.date(bySettingHour: 20, minute: 0, second: 0, of: day),
               let end = calendar.date(bySettingHour: 7, minute: 0, second: 0, of: nextDay),
               end < now {
                context.insert(TrackingEvent(type: .sleep, startTime: start, endTime: end, baby: baby))
            }

            // Single midday nap: 12:30 -> 14:25
            if let start = calendar.date(bySettingHour: 12, minute: 30, second: 0, of: day) {
                let end = start.addingTimeInterval(115 * 60)
                if end < now {
                    context.insert(TrackingEvent(type: .sleep, startTime: start, endTime: end, baby: baby))
                }
            }
        }

        // Today's midday nap ended ~2h 15m ago (or 12:30-14:20)
        let napEnd = now.addingTimeInterval(-135 * 60)
        let napStart = napEnd.addingTimeInterval(-110 * 60)
        if napStart > startOfToday {
            context.insert(TrackingEvent(type: .sleep, startTime: napStart, endTime: napEnd, baby: baby))
        }
    }
}

struct ScreenshotRootView: View {
    let screen: ScreenshotScreen

    var body: some View {
        switch screen {
        case .homeSleeping, .homeAwake, .quickTrackers, .multiBaby:
            ContentView()
        case .trends:
            NavigationStack {
                TrendsView()
            }
        case .profile:
            BabyProfileSheet()
        }
    }
}
#endif
