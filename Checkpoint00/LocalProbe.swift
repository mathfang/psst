import SwiftUI
import EventKit
#if os(macOS)
import SQLite3
#endif

enum Check {
    static func conflict(_ windows: [DateInterval]) -> Bool {
        var latest = Date.distantPast
        for window in windows.sorted(by: { $0.start < $1.start }) where window.duration > 0 {
            if window.start < latest { return true }
            latest = max(latest, window.end)
        }
        return false
    }

    #if os(macOS)
    static func message(_ path: String) -> String {
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        guard sqlite3_open_v2(path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            return "Unavailable. Check Messages sync and Full Disk Access, then reopen the probe."
        }
        // Return a boolean only. Do not select the message, handles, or conversation identifiers.
        let sql = """
        SELECT EXISTS(SELECT 1 FROM message WHERE is_from_me = 0
        AND service = 'iMessage' AND (length(text) > 0 OR length(attributedBody) > 0) LIMIT 1)
        """
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK,
              sqlite3_step(stmt) == SQLITE_ROW else { return "Database unavailable or unsupported schema." }
        return sqlite3_column_int(stmt, 0) == 1 ? "Incoming iMessage found. Content stayed on this Mac." : "Readable. No matching incoming message."
    }
    #endif
}

#if !TESTING
@main struct LocalProbe: App {
    var body: some Scene { WindowGroup { ProbeView() } }
}
struct ProbeView: View {
    @State private var calendar = "Unchecked"
    @State private var messages = "Unchecked"
    @State private var store = EKEventStore()
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("psst   /   00").font(.title.bold()).foregroundStyle(.green)
            Text("Local source check").font(.title2.bold())
            Text("No content leaves this device. Nothing is saved or changed.").foregroundStyle(.secondary)
            Divider()
            Button("Check Calendar") { Task { await checkCalendar() } }
            Text(calendar).accessibilityLabel(calendar)
            #if os(macOS)
            Divider()
            Button("Check Messages") {
                messages = Check.message(NSHomeDirectory() + "/Library/Messages/chat.db")
            }
            Text(messages)
            #endif
        }.padding(28)
        #if os(macOS)
        .frame(width: 490, height: 390, alignment: .topLeading)
        #endif
        .preferredColorScheme(.dark)
    }

    @MainActor func checkCalendar() async {
        do {
            guard try await store.requestFullAccessToEvents() else {
                calendar = "Calendar access denied."
                return
            }
            let now = Date()
            let query = store.predicateForEvents(withStart: now, end: now.addingTimeInterval(14*86400), calendars: nil)
            let windows = store.events(matching: query).compactMap { e -> DateInterval? in
                guard !e.isAllDay, e.status != .canceled, e.availability != .free,
                      let s = e.startDate, let end = e.endDate, end > s else { return nil }
                return DateInterval(start: s, end: end)
            }
            calendar = "Next 14 days: \(windows.count) timed events. Potential overlap: \(Check.conflict(windows) ? "yes" : "no")."
        } catch { calendar = "Calendar unavailable. Review access in Settings." }
    }
}
#endif
