import SwiftUI
import WidgetKit

// Sabaha Kadar ana ekran / kilit ekranı widget'ı. Veriyi uygulama yazar
// (AppDelegate.swift > HomeWidgetPlugin): App Group'ta "days" anahtarında
// önümüzdeki 14 günün nöbetçileri (JSON). Widget her gece yarısı kendiliğinden
// sonraki güne geçer; uygulama açılmasa da 14 gün doğru kalır.
// Widget hedefinin en düşük iOS sürümü 17.0 olmalı (containerBackground).

private let appGroup = "group.com.nobet.nobetListesi"

struct WidgetDayData: Decodable {
  let d: String
  let r: Bool
  let n: [String]
  let t: [String]
  let a: [String]
  let m: String?
}

struct WidgetPayload: Decodable {
  let selfName: String?
  let days: [WidgetDayData]

  enum CodingKeys: String, CodingKey {
    case selfName = "self"
    case days
  }
}

struct DutyEntry: TimelineEntry {
  let date: Date
  let today: WidgetDayData?
  let tomorrow: WidgetDayData?
  let selfName: String?
  let hasData: Bool
}

private func dayKey(_ date: Date) -> String {
  let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
  return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
}

private func loadPayload() -> WidgetPayload? {
  guard let json = UserDefaults(suiteName: appGroup)?.string(forKey: "days"),
    let data = json.data(using: .utf8)
  else { return nil }
  return try? JSONDecoder().decode(WidgetPayload.self, from: data)
}

private func entry(for date: Date, payload: WidgetPayload?) -> DutyEntry {
  let next = Calendar.current.date(byAdding: .day, value: 1, to: date) ?? date
  let days = payload?.days ?? []
  return DutyEntry(
    date: date,
    today: days.first(where: { $0.d == dayKey(date) }),
    tomorrow: days.first(where: { $0.d == dayKey(next) }),
    selfName: payload?.selfName,
    hasData: payload != nil)
}

struct DutyProvider: TimelineProvider {
  func placeholder(in context: Context) -> DutyEntry {
    DutyEntry(
      date: Date(),
      today: WidgetDayData(
        d: "", r: true, n: ["Ayşe", "Banu"], t: ["Ali"], a: ["Nur"], m: nil),
      tomorrow: WidgetDayData(
        d: "", r: true, n: ["Cemile", "Derya"], t: ["Can"], a: [], m: nil),
      selfName: nil, hasData: true)
  }

  func getSnapshot(in context: Context, completion: @escaping (DutyEntry) -> Void) {
    completion(context.isPreview ? placeholder(in: context) : entry(for: Date(), payload: loadPayload()))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<DutyEntry>) -> Void) {
    let payload = loadPayload()
    let cal = Calendar.current
    let now = Date()
    var entries = [entry(for: now, payload: payload)]
    // Her gece yarısı bir sonraki güne geç (verideki günler kadar).
    var midnight = cal.startOfDay(for: now)
    for _ in 0..<max(1, payload?.days.count ?? 1) {
      guard let n = cal.date(byAdding: .day, value: 1, to: midnight) else { break }
      midnight = n
      entries.append(entry(for: midnight, payload: payload))
    }
    completion(Timeline(entries: entries, policy: .after(midnight)))
  }
}

// MARK: - Görünüm

private let navyTop = Color(red: 0x2C / 255, green: 0x4A / 255, blue: 0x9A / 255)
private let navyBottom = Color(red: 0x14 / 255, green: 0x26 / 255, blue: 0x59 / 255)
private let gold = Color(red: 0xF2 / 255, green: 0xC1 / 255, blue: 0x4E / 255)

private let trDay: DateFormatter = {
  let f = DateFormatter()
  f.locale = Locale(identifier: "tr_TR")
  f.dateFormat = "d MMMM EEEE"
  return f
}()

struct DayBlock: View {
  let title: String
  let day: WidgetDayData?
  let compact: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(title)
        .font(.caption2.weight(.bold))
        .foregroundColor(.white.opacity(0.7))
        .textCase(.uppercase)
      if let day = day, day.r {
        if !day.n.isEmpty {
          line(day.n.joined(separator: ", "), icon: "cross.case.fill")
        }
        if !day.t.isEmpty {
          line(day.t.joined(separator: ", "), icon: "waveform.path.ecg")
        }
        if !day.a.isEmpty && !compact {
          line("7A: " + day.a.joined(separator: ", "), icon: "sun.max.fill")
        }
        if day.n.isEmpty && day.t.isEmpty {
          Text("Nöbetçi yok").font(.caption).foregroundColor(.white.opacity(0.8))
        }
      } else {
        Text("Liste yok").font(.caption).foregroundColor(.white.opacity(0.8))
      }
    }
  }

  private func line(_ text: String, icon: String) -> some View {
    HStack(alignment: .top, spacing: 4) {
      Image(systemName: icon).font(.system(size: 9)).foregroundColor(.white.opacity(0.7))
        .padding(.top, 2)
      Text(text).font(.caption.weight(.semibold)).foregroundColor(.white)
        .lineLimit(compact ? 2 : 3)
        .minimumScaleFactor(0.8)
    }
  }
}

struct MeBadge: View {
  let shift: String
  var body: some View {
    Text("Nöbettesin · \(shift)")
      .font(.caption2.weight(.heavy))
      .foregroundColor(navyBottom)
      .padding(.horizontal, 6)
      .padding(.vertical, 2)
      .background(Capsule().fill(gold))
  }
}

struct SabahaKadarWidgetView: View {
  @Environment(\.widgetFamily) var family
  let entry: DutyEntry

  var body: some View {
    content.containerBackground(for: .widget) {
      LinearGradient(colors: [navyTop, navyBottom], startPoint: .top, endPoint: .bottom)
    }
  }

  @ViewBuilder var content: some View {
    switch family {
    case .accessoryRectangular:
      VStack(alignment: .leading, spacing: 1) {
        if let me = entry.today?.m {
          Text("Bugün nöbettesin · \(me)").font(.headline)
        } else {
          Text("Bugün nöbetçiler").font(.headline)
        }
        Text(names(entry.today)).font(.caption).lineLimit(2)
      }
    case .accessoryInline:
      if let me = entry.today?.m {
        Text("Bugün nöbettesin · \(me)")
      } else {
        Text(names(entry.today))
      }
    case .systemSmall:
      VStack(alignment: .leading, spacing: 4) {
        Text(trDay.string(from: entry.date))
          .font(.caption2).foregroundColor(.white.opacity(0.8)).lineLimit(1)
        if let me = entry.today?.m { MeBadge(shift: me) }
        DayBlock(title: "Bugün", day: entry.today, compact: true)
        Spacer(minLength: 0)
        if !entry.hasData {
          Text("Uygulamayı bir kez aç").font(.caption2).foregroundColor(.white.opacity(0.7))
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    default:
      VStack(alignment: .leading, spacing: 6) {
        HStack {
          Text(trDay.string(from: entry.date))
            .font(.caption.weight(.semibold)).foregroundColor(.white.opacity(0.85))
          Spacer()
          if let me = entry.today?.m { MeBadge(shift: me) }
        }
        HStack(alignment: .top, spacing: 12) {
          DayBlock(title: "Bugün", day: entry.today, compact: false)
            .frame(maxWidth: .infinity, alignment: .leading)
          DayBlock(title: "Yarın", day: entry.tomorrow, compact: false)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        Spacer(minLength: 0)
        if let me = entry.tomorrow?.m {
          Text("Yarın nöbetin var · \(me)")
            .font(.caption2.weight(.bold)).foregroundColor(gold)
        }
      }
    }
  }

  private func names(_ day: WidgetDayData?) -> String {
    guard let day = day, day.r else { return "Liste yok" }
    let all = day.n + day.t
    return all.isEmpty ? "Nöbetçi yok" : all.joined(separator: ", ")
  }
}

struct SabahaKadarWidget: Widget {
  let kind = "SabahaKadarWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: DutyProvider()) { entry in
      SabahaKadarWidgetView(entry: entry)
    }
    .configurationDisplayName("Nöbetçiler")
    .description("Bugün ve yarın kim nöbette; nöbetteysen \"Nöbettesin\".")
    .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
  }
}
