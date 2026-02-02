import WidgetKit
import SwiftUI

struct ScanEntry: TimelineEntry {
    let date: Date
}

struct ScanProvider: TimelineProvider {
    func placeholder(in context: Context) -> ScanEntry {
        ScanEntry(date: .now)
    }

    func getSnapshot(in context: Context, completion: @escaping (ScanEntry) -> Void) {
        completion(ScanEntry(date: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ScanEntry>) -> Void) {
        let entry = ScanEntry(date: .now)
        let timeline = Timeline(entries: [entry], policy: .never)
        completion(timeline)
    }
}

struct ScanWidgetEntryView: View {
    var entry: ScanEntry

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "wave.3.right")
                .font(.system(size: 40))
                .foregroundStyle(Color(red: 0.114, green: 0.725, blue: 0.329))

            Text("Scan Poster")
                .font(.headline)
                .foregroundStyle(Color(red: 0.114, green: 0.725, blue: 0.329))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .widgetURL(URL(string: "spotifyposter://scan"))
    }
}

struct ScanWidget: Widget {
    let kind: String = "ScanWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ScanProvider()) { entry in
            ScanWidgetEntryView(entry: entry)
                .containerBackground(.black, for: .widget)
        }
        .configurationDisplayName("Quick Scan")
        .description("Tap to scan an NFC poster tag.")
        .supportedFamilies([.systemSmall])
    }
}
