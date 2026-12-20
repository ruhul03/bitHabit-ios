import SwiftUI

/// GitHub-style contribution heat map grid aligned by calendar weeks (Sun..Sat columns).
struct ContributionGridView: View {
    let habit: Habit
    let logsByDate: [String: HabitLog]
    var weeks: Int = 18
    var cellSize: CGFloat = 11
    var spacing: CGFloat = 3
    var tileShape: TileShape = .rounded
    var showLabels: Bool = false
    var onSelectDate: ((String) -> Void)? = nil

    @Environment(\.colorScheme) private var colorScheme

    private var gridColumns: [[Date?]] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let weekday = cal.component(.weekday, from: today) // 1 = Sun ... 7 = Sat
        let totalDaysInGrid = (weeks - 1) * 7 + weekday

        guard let startDate = cal.date(byAdding: .day, value: -(totalDaysInGrid - 1), to: today) else {
            return []
        }

        var columns: [[Date?]] = []
        var cursor = startDate
        for w in 0..<weeks {
            var col: [Date?] = []
            for d in 0..<7 {
                if w == weeks - 1 && (d + 1) > weekday {
                    col.append(nil)
                } else {
                    col.append(cursor)
                    cursor = cal.date(byAdding: .day, value: 1, to: cursor) ?? cursor
                }
            }
            columns.append(col)
        }
        return columns
    }

    private func monthLabel(for colIndex: Int, in cols: [[Date?]]) -> String? {
        guard let firstDay = cols[colIndex].compactMap({ $0 }).first else { return nil }
        let cal = Calendar.current
        let month = cal.component(.month, from: firstDay)
        if colIndex == 0 {
            return DateHelper.shortMonth(from: firstDay)
        }
        if let prevDay = cols[colIndex - 1].compactMap({ $0 }).first,
           cal.component(.month, from: prevDay) != month {
            return DateHelper.shortMonth(from: firstDay)
        }
        return nil
    }

    var body: some View {
        let cols = gridColumns
        HStack(alignment: .top, spacing: 6) {
            if showLabels {
                VStack(spacing: spacing) {
                    Color.clear.frame(height: 14)
                    ForEach(0..<7, id: \.self) { row in
                        let label: String = switch row {
                        case 1: "M"
                        case 3: "W"
                        case 5: "F"
                        default: ""
                        }
                        Text(label)
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 12, height: cellSize)
                    }
                }
            }

            HStack(alignment: .top, spacing: spacing) {
                ForEach(Array(cols.enumerated()), id: \.offset) { colIndex, column in
                    VStack(spacing: spacing) {
                        if showLabels {
                            Text(monthLabel(for: colIndex, in: cols) ?? "")
                                .font(.system(size: 9, weight: .medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .frame(width: cellSize, height: 14, alignment: .leading)
                        }

                        ForEach(0..<7, id: \.self) { row in
                            if let date = column[row] {
                                let dateStr = DateHelper.string(from: date)
                                let log = logsByDate[dateStr]
                                let cell = cellView(
                                    for: log,
                                    isToday: Calendar.current.isDateInToday(date),
                                    isScheduled: habit.isScheduled(on: date)
                                )
                                if let onSelectDate {
                                    Button {
                                        onSelectDate(dateStr)
                                    } label: {
                                        cell
                                    }
                                    .buttonStyle(.plain)
                                } else {
                                    cell
                                }
                            } else {
                                Color.clear
                                    .frame(width: cellSize, height: cellSize)
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func cellView(for log: HabitLog?, isToday: Bool, isScheduled: Bool) -> some View {
        let eval = habit.evaluate(log: log)
        let emptyColor = colorScheme == .dark
            ? Color.white.opacity(isScheduled ? 0.09 : 0.04)
            : Color.black.opacity(isScheduled ? 0.07 : 0.03)

        let fillColor: Color = {
            if eval.isRest {
                return Color.cyan.opacity(0.45)
            }
            if eval.isSlip {
                return Color.red.opacity(0.85)
            }
            if eval.ratio <= 0 {
                return emptyColor
            }
            let opacity = eval.ratio >= 1.0 ? 1.0 : (0.32 + 0.55 * eval.ratio)
            return habit.color.opacity(opacity)
        }()

        let radius: CGFloat = tileShape == .circle ? cellSize / 2 : max(2, cellSize * 0.22)

        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(fillColor)
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(isToday ? Color.primary.opacity(0.55) : Color.clear, lineWidth: 1)
            )
            .frame(width: cellSize, height: cellSize)
    }
}
