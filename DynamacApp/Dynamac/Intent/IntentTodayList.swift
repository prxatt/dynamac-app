import SwiftUI

struct IntentTodayList: View {
    var minimal = false
    @ObservedObject private var board = IntentPlanBoard.shared
    var body: some View {
        IntentPanelFrame(variant: .today) {
            HStack(alignment: .top, spacing: 12) {
                IntentTodayDateRail()
                Rectangle().fill(IntentPalette.ink.opacity(0.18)).frame(width: 0.5)
                if board.showWeather {
                    IntentWeatherHourly(dayKey: board.selectedBand.key, isToday: board.selectedBand.isToday).transition(.opacity.combined(with: .offset(y: 4)))
                } else {
                    IntentDayAgenda(day: board.selectedBand, showDateRail: true).transition(.opacity.combined(with: .offset(y: 4)))
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
