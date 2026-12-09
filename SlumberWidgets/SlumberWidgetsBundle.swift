//
//  SlumberWidgetsBundle.swift
//  SlumberWidgets
//
//  Created by Daniel Kartin on 06/12/2026.
//

import WidgetKit
import SwiftUI

@main
struct SlumberWidgetsBundle: WidgetBundle {
    var body: some Widget {
        SleepTrackerWidget()
        QuickLogWidget()
        SleepLiveActivity()
        PumpLiveActivity()
        SleepControlWidget()
        PauseSleepControlWidget()
    }
}
