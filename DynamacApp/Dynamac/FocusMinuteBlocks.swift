import Foundation

/// One cell per minute; only whole elapsed minutes become complete.
struct FocusMinuteBlocks {
    let count: Int
    init(minutes: Int) { count = min(240, max(1, minutes)) }
    var columns: Int { Int(ceil(sqrt(Double(count)))) }
    var rows: Int { (count + columns - 1) / columns }

    struct Layout {
        let columns: Int
        let rows: Int
        let side: Double
    }
    /// Square cells span the width; add columns until every row fits the available height.
    func layout(width: Double, height: Double, gap: Double = 3) -> Layout {
        guard width.isFinite, height.isFinite, width > 0, height > 0 else { return Layout(columns: columns, rows: rows, side: 1) }
        var columns = min(count, max(1, Int(ceil(sqrt(Double(count) * width / height)))))
        while columns < count {
            let rows = (count + columns - 1) / columns
            let side = max(0.1, (width - Double(columns - 1) * gap) / Double(columns))
            if Double(rows) * side + Double(rows - 1) * gap <= height { break }
            columns += 1
        }
        let rows = (count + columns - 1) / columns
        return Layout(columns: columns, rows: rows, side: max(0.1, min(height, (width - Double(columns - 1) * gap) / Double(columns))))
    }

    func completed(secondsRemaining: Int) -> Int {
        let remaining = min(count * 60, max(0, secondsRemaining))
        return (count * 60 - remaining) / 60
    }

    func spatialOrder(index: Int, seed: Int, layoutColumns: Int? = nil) -> Double {
        let columns = layoutColumns ?? self.columns
        let rows = (count + columns - 1) / columns
        let x = Double(index % columns) / Double(max(1, columns - 1))
        let y = Double(index / columns) / Double(max(1, rows - 1))
        switch ((seed % 4) + 4) % 4 {
        case 0: return abs(x - 0.5) * 2
        case 1: return (x + y) / 2
        case 2: return abs(x - 0.5) + abs(y - 0.5)
        default: return (1 - x + y) / 2
        }
    }

    func completionOrder(seed: Int, layoutColumns: Int? = nil) -> [Int] {
        (0..<count).sorted {
            let a = spatialOrder(index: $0, seed: seed, layoutColumns: layoutColumns), b = spatialOrder(index: $1, seed: seed, layoutColumns: layoutColumns)
            return a == b ? $0 < $1 : a < b
        }
    }
}
