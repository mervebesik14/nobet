import SwiftUI
import WidgetKit

// Sabaha Kadar ana ekran / kilit ekranı widget'ı. Veriyi uygulama yazar
// (AppDelegate.swift > HomeWidgetPlugin): App Group'ta "days" anahtarında
// önümüzdeki 14 günün nöbetçileri (JSON). Widget her gece yarısı kendiliğinden
// sonraki güne geçer; uygulama açılmasa da 14 gün doğru kalır.
// Widget hedefinin en düşük iOS sürümü 17.0 olmalı (containerBackground).

private let appGroup = "group.com.nobet.nobetListesi"

/// Bir kişi: kısa ad (p) ve vardiya kodu (c; 24 ise yok).
struct WidgetPersonData: Decodable {
  let p: String
  let c: String?
}

struct WidgetDayData: Decodable {
  let d: String
  let r: Bool
  /// Hemşireler (nöbet, sonra 7A / ek mesai), kendi kodlarıyla.
  let n: [WidgetPersonData]
  /// Teknikerler (24, 16A, 16B, sonra 7A / ek mesai).
  let t: [WidgetPersonData]
  /// Nöbet (24, 16A, 16B…); 7A / ek mesai değil.
  let m: String?
  /// Nöbette değil, gündüz çalışıyor (7A, ek mesai).
  let g: String?

  /// Kendi adın listede yazmaz (rozette / "SEN" etiketinde görünür).
  func without(_ name: String?) -> WidgetDayData {
    guard let name = name else { return self }
    return WidgetDayData(
      d: d, r: r, n: n.filter { $0.p != name }, t: t.filter { $0.p != name }, m: m, g: g)
  }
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
    today: days.first(where: { $0.d == dayKey(date) })?.without(payload?.selfName),
    tomorrow: days.first(where: { $0.d == dayKey(next) })?.without(payload?.selfName),
    selfName: payload?.selfName,
    hasData: payload != nil)
}

struct DutyProvider: TimelineProvider {
  func placeholder(in context: Context) -> DutyEntry {
    DutyEntry(
      date: Date(),
      today: WidgetDayData(
        d: "", r: true,
        n: [WidgetPersonData(p: "Ayşe", c: nil), WidgetPersonData(p: "Banu", c: "16A")],
        t: [WidgetPersonData(p: "Ali", c: nil), WidgetPersonData(p: "Veli", c: "7A")],
        m: nil, g: nil),
      tomorrow: WidgetDayData(
        d: "", r: true,
        n: [WidgetPersonData(p: "Cemile", c: nil), WidgetPersonData(p: "Derya", c: nil)],
        t: [WidgetPersonData(p: "Can", c: "16B")],
        m: nil, g: nil),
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
private let navyBottom = Color(red: 0x0F / 255, green: 0x1D / 255, blue: 0x47 / 255)
private let gold = Color(red: 0xF6 / 255, green: 0xC4 / 255, blue: 0x4F / 255)
private let nurseTint = Color(red: 0x7F / 255, green: 0xA8 / 255, blue: 0xFF / 255)
private let techTint = Color(red: 0x4F / 255, green: 0xD8 / 255, blue: 0xB8 / 255)
private let dayTint = Color(red: 0xFF / 255, green: 0xA9 / 255, blue: 0x4D / 255)

private func trFormatter(_ format: String) -> DateFormatter {
  let f = DateFormatter()
  f.locale = Locale(identifier: "tr_TR")
  f.dateFormat = format
  return f
}

private let dayNumber = trFormatter("d")
private let weekdayName = trFormatter("EEEE")
private let monthName = trFormatter("MMMM")
private let shortDate = trFormatter("d MMM EEE")

private func rounded(_ size: CGFloat, _ weight: Font.Weight) -> Font {
  .system(size: size, weight: weight, design: .rounded)
}

/// Büyük gün numarası, yanında gün ve ay adı.
struct DateHeader: View {
  let date: Date
  let big: CGFloat

  var body: some View {
    HStack(alignment: .center, spacing: 6) {
      Text(dayNumber.string(from: date))
        .font(rounded(big, .bold))
        .foregroundColor(.white)
      VStack(alignment: .leading, spacing: 0) {
        Text(weekdayName.string(from: date))
          .font(rounded(15, .bold))
          .foregroundColor(.white)
        Text(monthName.string(from: date))
          .font(rounded(13, .semibold))
          .foregroundColor(.white.opacity(0.6))
      }
      .lineLimit(1)
      .minimumScaleFactor(0.8)
    }
  }
}

/// Renkli daire içinde rol simgesi ve adlar.
/// Radyasyon işareti (SF Symbols'ta yok; metin karakteri, emoji değil).
private let radiationGlyph = "\u{2622}\u{FE0E}"

struct RoleRow: View {
  /// SF Symbol adı; [glyph] verilirse onun yerine metin karakteri çizilir.
  var icon: String = ""
  var glyph: String? = nil
  let tint: Color
  let people: [WidgetPersonData]
  let size: CGFloat
  /// Satır sınırı; nil ise gerektiği kadar satır (sığmazsa yazı küçülür).
  var lines: Int? = nil

  var body: some View {
    HStack(alignment: .center, spacing: 6) {
      ZStack {
        Circle().fill(tint.opacity(0.25))
        if let glyph = glyph {
          Text(glyph)
            .font(.system(size: size * 0.8, weight: .bold))
            .foregroundColor(tint)
        } else {
          Image(systemName: icon)
            .font(.system(size: size * 0.62, weight: .bold))
            .foregroundColor(tint)
        }
      }
      .frame(width: size + 6, height: size + 6)
      namesText(people, size: size, colored: true)
        .foregroundColor(.white)
        .multilineTextAlignment(.center)
        .lineLimit(lines)
        .minimumScaleFactor(0.6)
    }
  }
}

/// Vardiya kodunun rengi (uygulamadaki liste hapları gibi).
private func codeColor(_ code: String) -> Color {
  switch code {
  case "16A": return Color(red: 0xC0 / 255, green: 0x9B / 255, blue: 0xFF / 255)
  case "16B": return Color(red: 0xA8 / 255, green: 0xBC / 255, blue: 0xDB / 255)
  case "7A": return dayTint
  default: return Color(red: 0x5E / 255, green: 0xD3 / 255, blue: 0xF3 / 255)
  }
}

/// "Ayşe, Banu 16A, Nur 7A": adlar, yanında renkli ve kalın vardiya kodu.
/// [colored] false ise (kilit ekranı) kod yalnız kalın.
func namesText(_ people: [WidgetPersonData], size: CGFloat, colored: Bool) -> Text {
  var out = Text("")
  for (i, person) in people.enumerated() {
    if i > 0 { out = out + Text(", ").font(rounded(size, .semibold)) }
    out = out + Text(person.p).font(rounded(size, .semibold))
    if let c = person.c {
      let code = Text(" " + c).font(rounded(size - 2, .heavy))
      out = out + (colored ? code.foregroundColor(codeColor(c)) : code)
    }
  }
  return out
}

/// Kişi sayısına göre yazı boyu: az kişi büyük, çok kişi küçük yazılır
/// (sığmazsa ayrıca küçülür).
func adaptiveSize(_ base: CGFloat, _ day: WidgetDayData?) -> CGFloat {
  let count = (day?.n.count ?? 0) + (day?.t.count ?? 0)
  switch count {
  case 0...2: return base + 5
  case 3...4: return base + 3
  case 5...6: return base + 1
  default: return base
  }
}

/// Bir günün çalışanları: hemşireler ve teknikerler kendi satırlarında
/// (7A ve 16A / 16B kodlarıyla), ortalı; yazı boyu kişi sayısına göre.
struct DutyList: View {
  let day: WidgetDayData?
  let base: CGFloat
  var lines: Int? = nil

  init(day: WidgetDayData?, size: CGFloat, lines: Int? = nil) {
    self.day = day
    self.base = size
    self.lines = lines
  }

  private var size: CGFloat { adaptiveSize(base, day) }

  var body: some View {
    VStack(alignment: .center, spacing: 6) {
      if let day = day, day.r {
        if !day.n.isEmpty {
          RoleRow(
            icon: "waveform.path.ecg", tint: nurseTint, people: day.n, size: size, lines: lines)
        }
        if !day.t.isEmpty {
          RoleRow(
            glyph: radiationGlyph, tint: techTint, people: day.t, size: size, lines: lines)
        }
        if day.n.isEmpty && day.t.isEmpty {
          note("Nöbetçi yok")
        }
      } else {
        note("Liste yok")
      }
    }
  }

  private func note(_ text: String) -> some View {
    Text(text).font(rounded(size - 1, .medium)).foregroundColor(.white.opacity(0.7))
  }
}

/// "Nöbettesin · 24" (altın) ya da gündüz çalışıyorsa "Bugün 7A" (turuncu).
struct MeBadge: View {
  let text: String
  var daytime: Bool = false

  var body: some View {
    HStack(spacing: 3) {
      Image(systemName: daytime ? "sun.max.fill" : "star.fill")
        .font(.system(size: 8, weight: .heavy))
      Text(text).font(rounded(11, .heavy))
    }
    .foregroundColor(navyBottom)
    .padding(.horizontal, 8)
    .padding(.vertical, 3)
    .background(Capsule().fill(daytime ? dayTint : gold))
    .lineLimit(1)
  }
}

/// Bugün için rozet: nöbetteyse "Nöbettesin", gündüz çalışıyorsa "Bugün 7A".
@ViewBuilder func todayBadge(_ day: WidgetDayData?) -> some View {
  if let m = day?.m {
    MeBadge(text: "Nöbettesin · \(m)")
  } else if let g = day?.g {
    MeBadge(text: "Bugün \(g)", daytime: true)
  }
}

/// Orta boyda Bugün / Yarın paneli.
struct DayPanel: View {
  let title: String
  let day: WidgetDayData?
  let highlight: Bool
  /// Başlıkta küçük tarih ("3 Ara Çar"); orta boyda üst tarih satırı yok.
  var date: Date? = nil
  var size: CGFloat = 13

  var body: some View {
    VStack(alignment: .center, spacing: 6) {
      HStack(spacing: 5) {
        Text(title)
          .font(rounded(11, .heavy))
          .kerning(1.2)
          .foregroundColor(highlight ? gold : .white.opacity(0.65))
        if let date = date {
          Text(shortDate.string(from: date))
            .font(rounded(14, .bold))
            .foregroundColor(.white)
        }
        if let m = day?.m {
          Text("· SEN \(m)")
            .font(rounded(11, .heavy))
            .foregroundColor(gold)
        } else if let g = day?.g {
          Text("· SEN \(g)")
            .font(rounded(11, .heavy))
            .foregroundColor(dayTint)
        }
      }
      .lineLimit(1)
      .minimumScaleFactor(0.7)
      Spacer(minLength: 0)
      DutyList(day: day, size: size)
      Spacer(minLength: 0)
    }
    .padding(9)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .background(
      RoundedRectangle(cornerRadius: 14, style: .continuous)
        .fill(Color.white.opacity(0.09))
    )
    .overlay(
      RoundedRectangle(cornerRadius: 14, style: .continuous)
        .stroke(highlight ? gold.opacity(0.8) : Color.white.opacity(0.12), lineWidth: 1)
    )
  }
}

struct SabahaKadarWidgetView: View {
  @Environment(\.widgetFamily) var family
  let entry: DutyEntry

  private var isLockScreen: Bool {
    family == .accessoryRectangular || family == .accessoryCircular
      || family == .accessoryInline
  }

  var body: some View {
    if isLockScreen {
      // Kilit ekranında sistem tek renge boyar; zemin yarı saydam cam panel.
      content.containerBackground(for: .widget) { AccessoryWidgetBackground() }
    } else {
      content.containerBackground(for: .widget) {
        ZStack(alignment: .topTrailing) {
          LinearGradient(
            colors: [navyTop, navyBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
          Circle()
            .fill(Color.white.opacity(0.06))
            .frame(width: 120, height: 120)
            .offset(x: 40, y: -50)
        }
      }
    }
  }

  /// Kilit ekranı satırı: "Bugün ✚ Ayşe, Banu ∿ Ali" (kendi vardiyan önde).
  private func lockLine(_ title: String, _ day: WidgetDayData?) -> Text {
    var t = Text(title).font(.system(size: 12, weight: .heavy))
    if let m = day?.m {
      t = t + Text(" ") + Text(Image(systemName: "star.fill")) + Text(" Sen \(m)")
        .font(.system(size: 12, weight: .heavy))
    } else if let g = day?.g {
      t = t + Text(" ") + Text(Image(systemName: "sun.max.fill")) + Text(" Sen \(g)")
        .font(.system(size: 12, weight: .heavy))
    }
    guard let day = day, day.r else {
      return t + Text("  Liste yok").font(.system(size: 12, weight: .medium))
    }
    var names = Text("")
    if !day.n.isEmpty {
      names = names + Text("  ") + Text(Image(systemName: "waveform.path.ecg"))
        + Text(" ") + namesText(day.n, size: 12, colored: false)
    }
    if !day.t.isEmpty {
      names = names + Text("  ") + Text(radiationGlyph)
        + Text(" ") + namesText(day.t, size: 12, colored: false)
    }
    if day.n.isEmpty && day.t.isEmpty { names = Text("  Nöbetçi yok") }
    return t + names
  }

  @ViewBuilder var content: some View {
    switch family {
    case .accessoryRectangular:
      VStack(alignment: .leading, spacing: 3) {
        lockLine("Bugün", entry.today)
          .lineLimit(2)
          .minimumScaleFactor(0.75)
          .widgetAccentable()
        lockLine("Yarın", entry.tomorrow)
          .lineLimit(2)
          .minimumScaleFactor(0.75)
          .opacity(0.85)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    case .accessoryCircular:
      VStack(spacing: -1) {
        if let m = entry.today?.m {
          Text("NÖBET").font(.system(size: 8, weight: .heavy))
          Text(m).font(rounded(19, .bold)).minimumScaleFactor(0.6)
        } else if let g = entry.today?.g {
          Image(systemName: "sun.max.fill").font(.system(size: 9, weight: .bold))
          Text(g).font(rounded(19, .bold)).minimumScaleFactor(0.6)
        } else if let m = entry.tomorrow?.m {
          Text("YARIN").font(.system(size: 8, weight: .heavy))
          Text(m).font(rounded(19, .bold)).minimumScaleFactor(0.6)
        } else {
          Image(systemName: "moon.stars.fill").font(.system(size: 9, weight: .bold))
          Text(dayNumber.string(from: entry.date)).font(rounded(20, .bold))
        }
      }
      .widgetAccentable()
    case .accessoryInline:
      if let me = entry.today?.m {
        Text("Bugün nöbettesin · \(me)")
      } else if let g = entry.today?.g {
        Text("Bugün \(g) çalışıyorsun")
      } else {
        Text(names(entry.today))
      }
    case .systemSmall:
      VStack(alignment: .center, spacing: 6) {
        DateHeader(date: entry.date, big: 34)
        todayBadge(entry.today)
        Spacer(minLength: 0)
        DutyList(day: entry.today, size: 14, lines: 3)
        Spacer(minLength: 0)
        if !entry.hasData {
          Text("Uygulamayı bir kez aç").font(rounded(10, .medium)).foregroundColor(.white.opacity(0.7))
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    case .systemLarge:
      VStack(alignment: .center, spacing: 10) {
        HStack(alignment: .center, spacing: 10) {
          DateHeader(date: entry.date, big: 36)
          if entry.today?.m != nil || entry.today?.g != nil {
            todayBadge(entry.today)
          }
        }
        DayPanel(title: "BUGÜN", day: entry.today, highlight: false, size: 16)
        DayPanel(
          title: "YARIN", day: entry.tomorrow, highlight: entry.tomorrow?.m != nil,
          date: tomorrowDate, size: 16)
      }
    default:
      // Orta boy: üst tarih satırı yok, yer isimlere kalsın; tarih panel
      // başlıklarında, kendi durumun "SEN 24 / SEN 7A" olarak.
      HStack(alignment: .top, spacing: 8) {
        DayPanel(title: "BUGÜN", day: entry.today, highlight: false, date: entry.date)
        DayPanel(
          title: "YARIN", day: entry.tomorrow, highlight: entry.tomorrow?.m != nil,
          date: tomorrowDate)
      }
    }
  }

  private var tomorrowDate: Date {
    Calendar.current.date(byAdding: .day, value: 1, to: entry.date) ?? entry.date
  }

  private func names(_ day: WidgetDayData?) -> String {
    guard let day = day, day.r else { return "Liste yok" }
    let all = (day.n + day.t).map { $0.c == nil ? $0.p : "\($0.p) \($0.c!)" }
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
    .supportedFamilies([
      .systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryCircular,
      .accessoryInline,
    ])
  }
}
