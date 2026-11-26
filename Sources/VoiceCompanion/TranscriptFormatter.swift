import Foundation

enum TranscriptFormatter {
    /// Keeps recognized wording intact while making the result comfortable to paste.
    static func format(_ rawText: String) -> String {
        let collapsed = rawText
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard let first = collapsed.first else {
            return ""
        }

        let capitalized = first.uppercased() + collapsed.dropFirst()
        guard let last = capitalized.last, !".?!…".contains(last) else {
            return capitalized
        }

        return capitalized + "."
    }
}
