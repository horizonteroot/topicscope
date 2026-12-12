import Foundation

/// A line-based diff between two texts.
public enum LineDiff {
    public enum Kind: Equatable { case same, added, removed }

    public struct Line: Equatable, Identifiable {
        public let id: Int
        public let kind: Kind
        public let text: String
    }

    public static func diff(old: String, new: String) -> [Line] {
        let oldLines = old.components(separatedBy: "\n")
        let newLines = new.components(separatedBy: "\n")
        let difference = newLines.difference(from: oldLines)

        var removed = Set<Int>()
        var inserted = Set<Int>()
        for change in difference {
            switch change {
            case .remove(let offset, _, _): removed.insert(offset)
            case .insert(let offset, _, _): inserted.insert(offset)
            }
        }

        var lines: [Line] = []
        var oldIndex = 0
        var newIndex = 0
        func emit(_ kind: Kind, _ text: String) {
            lines.append(Line(id: lines.count, kind: kind, text: text))
        }
        while oldIndex < oldLines.count || newIndex < newLines.count {
            if oldIndex < oldLines.count, removed.contains(oldIndex) {
                emit(.removed, oldLines[oldIndex])
                oldIndex += 1
            } else if newIndex < newLines.count, inserted.contains(newIndex) {
                emit(.added, newLines[newIndex])
                newIndex += 1
            } else if newIndex < newLines.count {
                emit(.same, newLines[newIndex])
                oldIndex += 1
                newIndex += 1
            } else {
                break
            }
        }
        return lines
    }
}
