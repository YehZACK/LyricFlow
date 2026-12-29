import Foundation

/// Automatically translates foreign lyric lines to Traditional Chinese (zh-TW) using a batched request
/// so bilingual translations appear immediately without requiring any user API key.
public final class LyricTranslator: Sendable {
    public init() {}

    /// Returns true if the document already has translations or is predominantly CJK characters.
    public func needsTranslation(_ document: LyricsDocument) -> Bool {
        guard !document.lines.isEmpty else { return false }
        let existingTranslations = document.lines.filter {
            if let t = $0.translatedText, !t.isEmpty { return true }
            return false
        }.count
        if existingTranslations > max(1, document.lines.count / 3) {
            return false
        }

        let sample = document.lines.prefix(12).map(\.text).joined()
        guard !sample.isEmpty else { return false }
        let cjkCount = sample.unicodeScalars.filter { scalar in
            (0x4E00...0x9FFF).contains(scalar.value) || (0x3400...0x4DBF).contains(scalar.value)
        }.count
        let ratio = Double(cjkCount) / Double(sample.unicodeScalars.count)
        return ratio < 0.35
    }

    /// Translates all lines of a LyricsDocument in chunks separated by newlines for fast, context-aware output.
    public func translateToTraditionalChinese(_ document: LyricsDocument) async -> LyricsDocument {
        guard needsTranslation(document) else { return document }
        var updated = document
        let chunkSize = 25

        var start = 0
        while start < updated.lines.count {
            let end = min(start + chunkSize, updated.lines.count)
            let batchTexts = updated.lines[start..<end].map(\.text)
            let joined = batchTexts.joined(separator: "\n")

            if let translatedBatch = await translateTextBlock(joined, targetLang: "zh-TW") {
                let split = translatedBatch.components(separatedBy: "\n")
                for offset in 0..<(end - start) {
                    if offset < split.count {
                        let lineText = split[offset].trimmingCharacters(in: .whitespacesAndNewlines)
                        if !lineText.isEmpty && lineText != batchTexts[offset] {
                            updated.lines[start + offset].translatedText = lineText
                        }
                    }
                }
            }
            start = end
        }
        return updated
    }

    private func translateTextBlock(_ text: String, targetLang: String) async -> String? {
        var components = URLComponents(string: "https://translate.googleapis.com/translate_a/single")!
        components.queryItems = [
            URLQueryItem(name: "client", value: "gtx"),
            URLQueryItem(name: "sl", value: "auto"),
            URLQueryItem(name: "tl", value: targetLang),
            URLQueryItem(name: "dt", value: "t"),
            URLQueryItem(name: "q", value: text)
        ]

        guard let url = components.url else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 12
        req.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            guard let json = try JSONSerialization.jsonObject(with: data) as? [Any],
                  let segments = json.first as? [Any] else { return nil }

            var output = ""
            for seg in segments {
                if let pair = seg as? [Any], let translatedPart = pair.first as? String {
                    output += translatedPart
                }
            }
            return output.isEmpty ? nil : output
        } catch {
            return nil
        }
    }
}
