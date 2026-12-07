/// Moving the highlight through the panel's rows with the arrow keys.
enum RowSelection {
    /// The row one step from `current`. With nothing highlighted, or a row that went away,
    /// Down starts at the first row and Up at the last; at either end the highlight stays.
    static func next(after current: String?, in rows: [String], down: Bool) -> String? {
        guard let index = current.flatMap(rows.firstIndex(of:)) else {
            return down ? rows.first : rows.last
        }
        let next = down ? index + 1 : index - 1
        return rows.indices.contains(next) ? rows[next] : current
    }
}
