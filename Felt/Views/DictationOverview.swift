import SwiftUI

struct DictationOverview: View {
  @Environment(\.feltPalette) private var palette
  let library: Library
  let today: Date
  @Binding var period: DictationStats.Period
  @State private var hour: Int?

  var body: some View {
    let stats = DictationStats(library.entries, period: period, today: today)
    GeometryReader { geometry in
      HStack(spacing: geometry.size.width < 500 ? 12 : 18) {
        VStack(alignment: .leading, spacing: 18) {
          FeltSegments(options: DictationStats.Period.allCases, selection: $period, compact: true) {
            "统计" + $0.rawValue + "的本机记录"
          }.accessibilityLabel("统计范围")
          HStack(spacing: 10) {
            metric("听写字数", stats.characters.formatted(), "字")
              .help("只统计文字和数字，忽略标点与空格")
            metric(
              "听写时长",
              Duration.seconds(stats.seconds).formatted(
                .time(pattern: stats.seconds >= 3600 ? .hourMinuteSecond : .minuteSecond)), "")
            metric("平均速度", stats.charactersPerMinute?.formatted() ?? "—", "字/分")
              .help("总字数除以总听写时长")
          }
          .padding(.leading, 3)
        }
        Rectangle().fill(palette.rule).frame(width: 1, height: 76)
        activity(stats.hourly)
          .frame(width: min(220, geometry.size.width * 0.33))
      }.frame(maxHeight: .infinity)
    }.frame(height: 100)
  }

  private func activity(_ counts: [Int]) -> some View {
    let peak = Double(max(1, counts.max() ?? 0))
    return VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 5) {
        Image(systemName: "waveform").foregroundStyle(palette.accent)
        Text(hour.map { "\($0) 时 · \(counts[$0]) 字" } ?? "分时字数")
          .monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
      }.font(.system(size: 12, weight: .medium))
      HStack(spacing: 0) {
        ForEach(counts.indices, id: \.self) { index in
          let count = counts[index]
          Capsule()
            .fill(
              hour == index
                ? palette.ink : count == 0 ? palette.muted.opacity(0.32) : palette.accent
            )
            .frame(maxWidth: 5)
            .frame(height: count == 0 ? 4 : 7 + 40 * Double(count) / peak)
            .padding(.horizontal, 1)
            .frame(maxWidth: .infinity).frame(height: 50)
            .contentShape(Rectangle())
            .onHover { inside in
              if inside { hour = index } else if hour == index { hour = nil }
            }
            .accessibilityElement().accessibilityLabel("\(index) 时，\(count) 字")
        }
      }
      .background {
        HStack(spacing: 0) {
          ForEach(0..<4) { _ in
            Rectangle().fill(palette.rule).frame(width: 1).frame(
              maxWidth: .infinity, alignment: .leading)
          }
          Rectangle().fill(palette.rule).frame(width: 1)
        }
      }
      HStack(spacing: 0) {
        ForEach(["00", "06", "12", "18", "24"], id: \.self) { label in
          if label != "00" { Spacer(minLength: 0) }
          Text(label)
        }
      }
      .font(.system(size: 10, design: .rounded)).monospacedDigit().accessibilityHidden(true)
    }
    .foregroundStyle(palette.muted)
    .accessibilityElement(children: .contain).accessibilityLabel("各时段听写字数")
  }

  private func metric(_ title: String, _ value: String, _ unit: String) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack(alignment: .firstTextBaseline, spacing: 3) {
        Text(value).font(.system(size: 27, weight: .semibold, design: .rounded))
          .monospacedDigit().foregroundStyle(palette.ink)
        if !unit.isEmpty { Text(unit) }
      }
      .lineLimit(1).minimumScaleFactor(0.5)
      Text(title)
    }
    .font(.system(size: 12)).foregroundStyle(palette.muted)
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .combine)
  }
}
