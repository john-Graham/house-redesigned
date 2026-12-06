import Foundation

/// Picks a room name out of what was said while scanning.
/// "Okay, now we're in the upstairs hallway" becomes "Upstairs hallway".
enum SpokenRoomName {
    private static let roomWords: Set<String> = [
        "kitchen", "kitchenette", "bathroom", "bath", "bedroom", "hallway", "hall", "corridor",
        "office", "study", "den", "library", "basement", "attic", "loft", "garage", "workshop",
        "closet", "pantry", "entry", "entryway", "foyer", "vestibule", "mudroom", "laundry",
        "nursery", "playroom", "sunroom", "porch", "gym", "stairs", "stairway", "staircase", "landing"
    ]

    /// Words that are never part of a room's name. A name stops growing leftward when it meets one.
    private static let fillerWords: Set<String> = [
        "the", "a", "an", "this", "that", "is", "in", "we're", "were", "we", "are", "i'm", "im", "i", "am",
        "now", "here", "okay", "ok", "so", "and", "um", "uh", "to", "into", "of", "it's", "its",
        "that's", "thats", "called", "our", "my", "your", "at", "on", "for", "scanning", "entering",
        "leaving", "next", "then", "room"
    ]

    /// Returns the last room named in the transcript, or nil if none was heard.
    static func name(from transcript: String) -> String? {
        let words = transcript
            .replacingOccurrences(of: "’", with: "'")
            .lowercased()
            .split(whereSeparator: { $0 == " " || $0 == "\n" })
            .map { $0.trimmingCharacters(in: .punctuationCharacters) }
            .filter { !$0.isEmpty }
        guard !words.isEmpty else { return nil }

        var index = words.count - 1
        while index >= 0 {
            var start: Int?
            if roomWords.contains(words[index]) {
                start = index
            } else if words[index] == "room", index > 0, !fillerWords.contains(words[index - 1]) {
                // "living room", "dining room", "guest room", "furnace room"...
                start = index - 1
            }

            if var start {
                // Keep up to two describing words in front: "hall bathroom", "second floor hallway".
                var added = 0
                while added < 2, start > 0, !fillerWords.contains(words[start - 1]) {
                    start -= 1
                    added += 1
                }
                let name = words[start...index].joined(separator: " ")
                return name.prefix(1).uppercased() + String(name.dropFirst())
            }
            index -= 1
        }
        return nil
    }
}
