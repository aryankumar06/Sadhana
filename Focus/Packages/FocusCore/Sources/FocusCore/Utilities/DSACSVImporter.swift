import Foundation

/// Pure RFC-4180 CSV parser and idempotent key builder for DSA sheets (`DATA_MODEL.md` §7.3).
public enum DSACSVImporter {
    public static let maxBytes = 5 * 1024 * 1024
    public static let maxRows = 20_000

    private enum ColumnKind {
        case title
        case topic
        case difficulty
        case url
        case status
        case tags
        case notes
        case approach
        case unknown
    }

    public static func parse(_ rawCSV: String, sheetID: UUID) throws -> DSACSVParseResult {
        let byteCount = rawCSV.utf8.count
        guard byteCount <= maxBytes else {
            throw DSACSVImportError.fileTooLarge(maxBytes: maxBytes)
        }

        var cleaned = rawCSV
        if cleaned.hasPrefix("\u{FEFF}") {
            cleaned.removeFirst()
        }
        guard !cleaned.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DSACSVImportError.emptyInput
        }

        let records = parseRFC4180Records(cleaned)
        guard let headerRecord = records.first(where: { !isBlankRow($0.fields) }) else {
            throw DSACSVImportError.emptyInput
        }

        let headerKinds = headerRecord.fields.map(classifyHeader)
        guard let titleIndex = headerKinds.firstIndex(of: .title) else {
            throw DSACSVImportError.missingTitleColumn
        }

        let topicIndex = headerKinds.firstIndex(of: .topic)
        let difficultyIndex = headerKinds.firstIndex(of: .difficulty)
        let urlIndex = headerKinds.firstIndex(of: .url)
        let statusIndex = headerKinds.firstIndex(of: .status)
        let tagsIndex = headerKinds.firstIndex(of: .tags)
        let notesIndex = headerKinds.firstIndex(of: .notes)
        let approachIndex = headerKinds.firstIndex(of: .approach)
        let ignoredCount = headerKinds.filter { $0 == .unknown }.count

        let dataRecords = records
            .drop(while: { $0.lineNumber <= headerRecord.lineNumber })
            .filter { !isBlankRow($0.fields) }

        guard dataRecords.count <= maxRows else {
            throw DSACSVImportError.tooManyRows(maxRows: maxRows)
        }

        var parsedRows: [ParsedDSAProblemRow] = []
        var warnings: [DSACSVRowWarning] = []
        var seenBaseKeys = Set<String>()

        for record in dataRecords {
            let fields = record.fields
            let rawTitle = field(at: titleIndex, in: fields).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !rawTitle.isEmpty else {
                warnings.append(DSACSVRowWarning(lineNumber: record.lineNumber, message: "Missing problem title; row skipped."))
                continue
            }

            let topicName = topicIndex.map { field(at: $0, in: fields).trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
            let rawURL = urlIndex.map { field(at: $0, in: fields).trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
            var validatedURL = ""
            if !rawURL.isEmpty {
                if let normalized = validatedHTTPSURL(rawURL) {
                    validatedURL = normalized
                } else {
                    warnings.append(
                        DSACSVRowWarning(
                            lineNumber: record.lineNumber,
                            message: "Non-HTTPS or invalid URL ignored for '\(rawTitle)'."
                        )
                    )
                }
            }

            let rawDifficulty = difficultyIndex.map { field(at: $0, in: fields) } ?? ""
            let rawStatus = statusIndex.map { field(at: $0, in: fields) } ?? ""
            let rawTags = tagsIndex.map { field(at: $0, in: fields) } ?? ""
            let notes = notesIndex.map { field(at: $0, in: fields).trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
            let approach = approachIndex.map { field(at: $0, in: fields).trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""

            let baseImportKey = makeImportKey(title: rawTitle, topicName: topicName, urlString: validatedURL)
            let importKey: String
            if seenBaseKeys.insert(baseImportKey).inserted {
                importKey = baseImportKey
            } else {
                // Curated roadmaps (e.g. Striver A2Z) sometimes reference the same canonical URL across
                // two distinct steps or problem variations; preserve uniqueness per (topic, title)
                // while allowing genuine identical duplicates to collapse idempotently.
                let normalizedTitle = rawTitle.lowercased()
                let normalizedTopic = topicName.lowercased()
                importKey = "\(baseImportKey)#\(normalizedTopic)|\(normalizedTitle)"
            }
            let deterministicID = DeterministicUUID.v5(
                namespace: DeterministicUUID.dsaProblemNamespace,
                name: "\(sheetID.uuidString.lowercased())|\(importKey)"
            )

            parsedRows.append(
                ParsedDSAProblemRow(
                    lineNumber: record.lineNumber,
                    importKey: importKey,
                    deterministicID: deterministicID,
                    title: rawTitle,
                    topicName: topicName,
                    difficulty: DSADifficulty.fromRaw(rawDifficulty),
                    urlString: validatedURL,
                    platform: DSAPlatform.detect(fromURLString: validatedURL),
                    status: DSAProblemStatus.fromRaw(rawStatus),
                    tags: SortOrderCalculator.parseTags(rawTags),
                    notesText: notes,
                    solutionApproach: approach
                )
            )
        }

        return DSACSVParseResult(
            rows: parsedRows,
            warnings: warnings,
            ignoredColumnCount: ignoredCount
        )
    }

    public static func makeImportKey(title: String, topicName: String, urlString: String) -> String {
        if !urlString.isEmpty,
           var components = URLComponents(string: urlString),
           let scheme = components.scheme?.lowercased(),
           scheme == "https",
           let host = components.host?.lowercased(),
           !host.isEmpty {
            components.scheme = "https"
            components.host = host
            components.query = nil
            components.fragment = nil
            var path = components.path
            while path.count > 1 && path.hasSuffix("/") {
                path.removeLast()
            }
            components.path = path
            if let normalized = components.string?.lowercased() {
                return normalized
            }
        }
        let normalizedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let normalizedTopic = topicName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return "\(normalizedTitle)|\(normalizedTopic)"
    }

    public static func validatedHTTPSURL(_ rawURL: String) -> String? {
        let trimmed = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let url = URL(string: trimmed),
              url.scheme?.lowercased() == "https",
              let host = url.host,
              !host.isEmpty else {
            return nil
        }
        return url.absoluteString
    }

    // MARK: - Private RFC-4180 Scanner

    private struct RawCSVRecord {
        let lineNumber: Int
        let fields: [String]
    }

    private static func parseRFC4180Records(_ text: String) -> [RawCSVRecord] {
        let quote: UnicodeScalar = "\""
        let comma: UnicodeScalar = ","
        let cr: UnicodeScalar = "\r"
        let lf: UnicodeScalar = "\n"

        var records: [RawCSVRecord] = []
        var currentFields: [String] = []
        var currentScalars = String.UnicodeScalarView()
        var inQuotes = false
        var currentLine = 1
        var recordStartLine = 1

        let scalars = Array(text.unicodeScalars)
        var i = 0
        while i < scalars.count {
            let scalar = scalars[i]
            if inQuotes {
                if scalar == quote {
                    if i + 1 < scalars.count && scalars[i + 1] == quote {
                        currentScalars.append(quote)
                        i += 2
                        continue
                    } else {
                        inQuotes = false
                    }
                } else if scalar == cr {
                    currentScalars.append(lf)
                    if i + 1 < scalars.count && scalars[i + 1] == lf {
                        i += 1
                    }
                    currentLine += 1
                } else {
                    if scalar == lf { currentLine += 1 }
                    currentScalars.append(scalar)
                }
            } else {
                switch scalar {
                case quote:
                    let fieldSoFar = String(currentScalars)
                    if fieldSoFar.trimmingCharacters(in: .whitespaces).isEmpty {
                        currentScalars = String.UnicodeScalarView()
                        inQuotes = true
                    } else {
                        currentScalars.append(scalar)
                    }
                case comma:
                    currentFields.append(String(currentScalars))
                    currentScalars = String.UnicodeScalarView()
                case cr:
                    if i + 1 < scalars.count && scalars[i + 1] == lf {
                        i += 1
                    }
                    currentFields.append(String(currentScalars))
                    records.append(RawCSVRecord(lineNumber: recordStartLine, fields: currentFields))
                    currentFields = []
                    currentScalars = String.UnicodeScalarView()
                    currentLine += 1
                    recordStartLine = currentLine
                case lf:
                    currentFields.append(String(currentScalars))
                    records.append(RawCSVRecord(lineNumber: recordStartLine, fields: currentFields))
                    currentFields = []
                    currentScalars = String.UnicodeScalarView()
                    currentLine += 1
                    recordStartLine = currentLine
                default:
                    currentScalars.append(scalar)
                }
            }
            i += 1
        }

        if !currentScalars.isEmpty || !currentFields.isEmpty {
            currentFields.append(String(currentScalars))
            records.append(RawCSVRecord(lineNumber: recordStartLine, fields: currentFields))
        }
        return records
    }

    private static func classifyHeader(_ raw: String) -> ColumnKind {
        let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "_", with: " ")
        switch normalized {
        case "title", "problem", "problem title", "name":
            return .title
        case "topic", "category", "pattern":
            return .topic
        case "difficulty", "level":
            return .difficulty
        case "url", "link", "problem url", "problem link":
            return .url
        case "status", "state":
            return .status
        case "tags", "tag":
            return .tags
        case "notes", "note":
            return .notes
        case "approach", "solution", "solution approach":
            return .approach
        default:
            return .unknown
        }
    }

    private static func isBlankRow(_ fields: [String]) -> Bool {
        fields.allSatisfy { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    private static func field(at index: Int, in fields: [String]) -> String {
        guard index < fields.count else { return "" }
        return fields[index]
    }
}
