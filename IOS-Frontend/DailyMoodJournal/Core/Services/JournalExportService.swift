import Foundation
import UIKit

enum ExportFormat: String, CaseIterable, Identifiable, Sendable {
    case json = "JSON"
    case pdf = "PDF"

    var id: String { rawValue }
    var fileExtension: String {
        switch self {
        case .json: return "json"
        case .pdf: return "pdf"
        }
    }
}

enum ExportError: LocalizedError, Equatable {
    case noEntriesToExport
    case pdfGenerationFailed
    case fileWriteFailed(String)

    var errorDescription: String? {
        switch self {
        case .noEntriesToExport:
            return "There are no journal entries matching your export selection."
        case .pdfGenerationFailed:
            return "Could not generate a valid PDF document."
        case .fileWriteFailed(let reason):
            return "Could not write export file: \(reason)"
        }
    }
}

struct JournalExportPackage: Codable, Sendable {
    let exportedAt: Date
    let entryCount: Int
    let entries: [JournalEntry]
}

enum JournalExportService {
    static func generateExportFile(
        from entries: [JournalEntry],
        format: ExportFormat,
        includeDrafts: Bool,
        directory: URL? = nil
    ) throws -> URL {
        let filtered = entries.filter { includeDrafts || $0.status == .published }
            .sorted { $0.journalDate > $1.journalDate }

        guard !filtered.isEmpty else {
            throw ExportError.noEntriesToExport
        }

        let targetDir = directory ?? FileManager.default.temporaryDirectory
        let stamp = Int(Date().timeIntervalSince1970)
        let fileURL = targetDir.appendingPathComponent("DailyMoodJournal_Export_\(stamp).\(format.fileExtension)")

        let data: Data
        switch format {
        case .json:
            data = try makeJSONData(entries: filtered)
        case .pdf:
            data = try makePDFData(entries: filtered)
        }

        do {
            try data.write(to: fileURL, options: .atomic)
            return fileURL
        } catch {
            throw ExportError.fileWriteFailed(error.localizedDescription)
        }
    }

    static func clearTemporaryExportFiles(in directory: URL? = nil) {
        let targetDir = directory ?? FileManager.default.temporaryDirectory
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: targetDir,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return
        }
        for url in urls where url.lastPathComponent.hasPrefix("DailyMoodJournal_Export_") {
            try? FileManager.default.removeItem(at: url)
        }
    }

    static func makeJSONData(entries: [JournalEntry]) throws -> Data {
        let package = JournalExportPackage(
            exportedAt: Date(),
            entryCount: entries.count,
            entries: entries
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(package)
    }

    static func makePDFData(entries: [JournalEntry]) throws -> Data {
        let pageRect = CGRect(x: 0, y: 0, width: 612, height: 792)
        let margin: CGFloat = 44
        let contentWidth = pageRect.width - (margin * 2)

        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)
        let pdfData = renderer.pdfData { context in
            var y: CGFloat = margin

            func startNewPage() {
                context.beginPage()
                y = margin
            }

            func ensureSpace(_ needed: CGFloat) {
                if y + needed > pageRect.height - margin {
                    startNewPage()
                }
            }

            startNewPage()

            let headerAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.boldSystemFont(ofSize: 20),
                .foregroundColor: UIColor.label
            ]
            let subheaderAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 11),
                .foregroundColor: UIColor.secondaryLabel
            ]
            let titleAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.boldSystemFont(ofSize: 14),
                .foregroundColor: UIColor.label
            ]
            let metaAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 11, weight: .medium),
                .foregroundColor: UIColor.secondaryLabel
            ]
            let bodyAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 12),
                .foregroundColor: UIColor.label
            ]

            let header = "Daily Mood & Journal Reflection Log"
            header.draw(in: CGRect(x: margin, y: y, width: contentWidth, height: 28), withAttributes: headerAttrs)
            y += 28

            let subtitle = "Exported \(Date().formattedDateTime) • \(entries.count) \(entries.count == 1 ? "entry" : "entries")"
            subtitle.draw(in: CGRect(x: margin, y: y, width: contentWidth, height: 18), withAttributes: subheaderAttrs)
            y += 26

            for entry in entries {
                let notesText = entry.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? "No reflection notes."
                    : entry.notes
                let notesBounding = (notesText as NSString).boundingRect(
                    with: CGSize(width: contentWidth, height: .greatestFiniteMagnitude),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    attributes: bodyAttrs,
                    context: nil
                )

                let estimatedHeight = 46 + ceil(notesBounding.height) + 18
                if estimatedHeight < pageRect.height - (margin * 2) {
                    ensureSpace(estimatedHeight)
                } else {
                    ensureSpace(64)
                }

                let entryTitle = "\(entry.mood.emoji) \(entry.title)"
                entryTitle.draw(in: CGRect(x: margin, y: y, width: contentWidth, height: 20), withAttributes: titleAttrs)
                y += 20

                var metaParts = [
                    entry.journalDate.formattedMediumDate,
                    entry.mood.displayName,
                    entry.category.displayName,
                    entry.status.displayName
                ]
                if !entry.tags.isEmpty {
                    metaParts.append(entry.tags.map { "#\($0)" }.joined(separator: " "))
                }
                let metaLine = metaParts.joined(separator: " • ")
                metaLine.draw(in: CGRect(x: margin, y: y, width: contentWidth, height: 16), withAttributes: metaAttrs)
                y += 18

                let notesRect = CGRect(x: margin, y: y, width: contentWidth, height: ceil(notesBounding.height) + 4)
                (notesText as NSString).draw(in: notesRect, withAttributes: bodyAttrs)
                y += notesRect.height + 16
            }
        }

        guard pdfData.count > 100,
              String(data: pdfData.prefix(4), encoding: .ascii) == "%PDF" else {
            throw ExportError.pdfGenerationFailed
        }
        return pdfData
    }
}
